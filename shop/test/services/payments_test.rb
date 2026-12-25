require "test_helper"

class PaymentsTest < ActiveSupport::TestCase
  setup do
    @variant = create_product(stock: 5, price: 680).variants.first
    @order = place_order(@variant, quantity: 2)
    @payment, = start_payment(@order)
  end

  def paid_result(payment = @payment, **overrides)
    Gateways::Result.new(**{ outcome: :paid, merchant_trade_no: payment.merchant_trade_no, amount: payment.amount, provider_trade_no: "T#{payment.id}" }.merge(overrides))
  end

  test "付款成功：訂單成立、扣庫存、寄信" do
    assert_enqueued_with(job: Orders::PaidJob, args: [ @order.id ]) do
      assert_equal :paid, Payments::Apply.call(@payment, paid_result)
    end
    @order.reload
    assert_equal :to_ship, @order.state
    assert @order.test?, "測試模式的訂單要標記，營收才不會算進去"
    assert_nil @order.reserved_until
    assert_equal 3, @variant.reload.on_hand
  end

  test "金額不符不認列，並提醒店家" do
    assert_equal :amount_mismatch, Payments::Apply.call(@payment, paid_result(amount: 1))
    @order.reload
    assert_not @order.paid?
    assert_match "不符", @order.attention_reason
  end

  test "正式模式下的模擬付款不出貨" do
    @payment.update!(test_mode: false)
    assert_equal :simulated, Payments::Apply.call(@payment, paid_result(simulated: true))
    assert_not @order.reload.paid?
  end

  test "重複付款會提醒退款，不會重複扣庫存" do
    second, = start_payment(@order)
    Payments::Apply.call(@payment, paid_result)
    Payments::Apply.call(second, paid_result(second))
    assert_match "重複付款", @order.reload.attention_reason
    assert_equal 3, @variant.reload.on_hand

    # 退掉多收的那筆後，訂單仍然是已付款
    second.reload
    stub_request(:post, /DoAction/).to_return(body: "RtnCode=1&TradeNo=9&RtnMsg=OK")
    Orders::RefundPayment.call(payment: second, amount: second.amount, reason: "重複付款", restock: false, manual: false, user: nil)
    @order.reload
    assert_equal "paid", @order.payment_status
    assert_equal 0, @order.refunded_total
  end

  test "逾期後才收到款項：有庫存就補回來" do
    Orders::Cancel.call(@order, reason: "expired")
    assert_equal 0, @variant.reload.reserved
    assert_equal :paid, Payments::Apply.call(@payment, paid_result)
    @order.reload
    assert_not @order.cancelled?
    assert_equal 3, @variant.reload.on_hand
    assert_nil @order.attention_reason
  end

  test "逾期後才收到款項：沒庫存就請店家處理" do
    Orders::Cancel.call(@order, reason: "expired")
    Inventory::Ledger.set_on_hand!(@variant, 1)
    Payments::Apply.call(@payment, paid_result)
    assert_match "庫存已經不足", @order.reload.attention_reason
    assert_equal 1, @variant.reload.on_hand
  end

  test "先失敗再成功以成功為準，成功後的失敗通知不影響" do
    failed = Gateways::Result.new(outcome: :failed, merchant_trade_no: @payment.merchant_trade_no, failure_message: "拒絕")
    assert_equal :failed, Payments::Apply.call(@payment, failed)
    assert_equal :paid, Payments::Apply.call(@payment, paid_result)
    assert_equal :already_paid, Payments::Apply.call(@payment, failed)
    assert @order.reload.paid?
  end

  test "逾期釋放前先問金流，已付款的不會被取消" do
    travel_to @order.reload.reserved_until + 1.minute do
      stub_query("1")
      Orders::ExpireUnpaidJob.perform_now
      assert @order.reload.paid?
      assert_not @order.cancelled?
    end
  end

  test "確定沒付款就取消並釋放庫存" do
    travel_to @order.reload.reserved_until + 1.minute do
      stub_query("0")
      Orders::ExpireUnpaidJob.perform_now
      assert @order.reload.cancelled?
      assert_equal 0, @variant.reload.reserved
      assert_equal "expired", @payment.reload.status
    end
  end

  test "金流連不上時先等，超過 30 分鐘才取消" do
    stub_request(:post, /QueryTradeInfo/).to_raise(Net::ReadTimeout)
    travel_to(@order.reload.reserved_until + 1.minute) { Orders::ExpireUnpaidJob.perform_now }
    assert_not @order.reload.cancelled?
    travel_to(@order.reserved_until + 31.minutes) { Orders::ExpireUnpaidJob.perform_now }
    assert @order.reload.cancelled?
  end

  test "對帳會補上漏掉的通知" do
    stub_query("1")
    travel_to(5.minutes.from_now) { Payments::ReconcileJob.perform_now }
    assert @order.reload.paid?
    assert_equal "query", @payment.payment_events.last.kind
  end

  test "金流連續三次沒有回答就先停，下一輪再問" do
    4.times { start_payment(place_order(create_product.variants.first)) }
    blocked = stub_request(:post, /QueryTradeInfo/).to_return(status: 403)
    travel_to(5.minutes.from_now) { Payments::ReconcileJob.perform_now }
    assert_requested blocked, times: 3
    assert_equal 5, Payment.unsettled.count, "問不到不能當成付款失敗"

    travel_to(10.minutes.from_now) { Payments::ReconcileJob.perform_now }
    assert_requested blocked, times: 5
  end

  test "退款佔住額度，不能超過實收" do
    Payments::Apply.call(@payment, paid_result)
    @payment.reload
    stub_request(:post, /DoAction/).to_return(body: "RtnCode=1&TradeNo=9&RtnMsg=OK")
    refund = Orders::RefundPayment.call(payment: @payment, amount: 500, reason: "瑕疵", restock: false, manual: false, user: nil)
    assert_equal "succeeded", refund.status
    assert_equal "partially_refunded", @order.reload.payment_status
    assert_raises(Orders::RefundPayment::NotAllowed) do
      Orders::RefundPayment.call(payment: @payment, amount: @payment.amount, reason: "", restock: false, manual: false, user: nil)
    end
  end

  test "退款沒有得到回覆：標成不明並繼續佔住額度" do
    Payments::Apply.call(@payment, paid_result)
    stub_request(:post, /DoAction/).to_raise(Net::ReadTimeout)
    refund = Orders::RefundPayment.call(payment: @payment, amount: @payment.amount, reason: "", restock: true, manual: false, user: nil)
    assert_equal "unknown", refund.status
    assert_equal 3, @variant.reload.on_hand, "還不確定退款成功，不能先入庫"
    assert_equal 0, @payment.reload.refundable_amount
    assert_match "確認是否已退", @order.reload.attention_reason

    Orders::RefundPayment.resolve(refund, succeeded: true, user: nil)
    assert_equal "refunded", @order.reload.payment_status
    assert_equal 5, @variant.reload.on_hand
  end

  test "綠界退款：未請款時改用放棄授權" do
    Payments::Apply.call(@payment, paid_result)
    actions = []
    stub_request(:post, /DoAction/).to_return do |request|
      action = URI.decode_www_form(request.body).to_h["Action"]
      actions << action
      { body: action == "N" ? "RtnCode=1&TradeNo=9&RtnMsg=OK" : "RtnCode=0&RtnMsg=not captured" }
    end
    refund = Orders::RefundPayment.call(payment: @payment.reload, amount: @payment.amount, reason: "", restock: false, manual: false, user: nil)
    assert_equal "succeeded", refund.status
    assert_equal %w[R N], actions
  end

  test "往來紀錄會遮罩個資與金鑰" do
    event = PaymentEvent.record!(provider: "ecpay", kind: "notify", payload: { "card4no" => "2222", "vAccount" => "9103522175887271", "CheckMacValue" => "ABCDEF123", "RtnCode" => "1" })
    assert_equal "1", event.payload["RtnCode"]
    assert_not_includes event.payload.to_json, "91035221758872"
    assert_not_includes event.payload.to_json, "ABCDEF"
  end

  test "條碼繳費過了期限還要再等八天，免得錢在路上就把庫存放掉" do
    order = place_order(create_product.variants.first, payment_choice: "ecpay:barcode")
    payment, = start_payment(order, choice: "ecpay:barcode")
    assert payment.slow?
    assert_in_delta payment.pay_before + 8.days, order.reload.reserved_until, 1.second
  end

  test "銀行匯款不需要金流回傳網址，下單後直接給帳號" do
    order = place_order(create_product.variants.first, payment_choice: "bank_transfer:transfer")
    payment, redirect = start_payment(order, choice: "bank_transfer:transfer")

    assert payment.instructions?
    assert_equal "123456789012", payment.virtual_account
    assert_equal "https://shop.example.com/orders/#{order.number}", redirect.url
    assert_operator order.reload.reserved_until, :>, 2.days.from_now
  end

  private
    def stub_query(status)
      stub_request(:post, /QueryTradeInfo/).to_return do
        body = PaymentSimulator::Payloads.ecpay_text("MerchantTradeNo" => @payment.merchant_trade_no, "TradeNo" => "T9", "TradeAmt" => @payment.amount, "TradeStatus" => status, "PaymentDate" => "2026/12/25 10:00:00")
        { body: }
      end
    end
end
