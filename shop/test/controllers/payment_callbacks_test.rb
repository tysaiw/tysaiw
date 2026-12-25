require "test_helper"

# 金流回傳的網址對全世界開放，這裡把「誰都能打」的情況都試過一遍
class PaymentCallbacksTest < ActionDispatch::IntegrationTest
  LIVE_ECPAY = { "merchant_id" => "3344556", "hash_key" => "LiveKey0LiveKey0", "hash_iv" => "LiveIV00LiveIV00" }.freeze

  setup do
    @variant = create_product(stock: 5, price: 680).variants.first
    @order = place_order(@variant, quantity: 2)
    @payment, = start_payment(@order)
    @trade = trade_for(@payment)
  end

  test "綠界通知：驗過簽章才認列，重送只算一次" do
    fields = ecpay_paid
    assert_enqueued_jobs 1, only: Orders::PaidJob do
      3.times do
        post payment_notify_path("ecpay"), params: fields
        assert_response :ok
        assert_equal "1|OK", response.body
      end
    end
    assert @order.reload.paid?
    assert_equal 3, @variant.reload.on_hand
    assert_equal %w[paid already_paid already_paid], PaymentEvent.where(kind: "notify").order(:id).pluck(:outcome)
  end

  test "內容被改過就不認列，留下紀錄" do
    post payment_notify_path("ecpay"), params: ecpay_paid.merge("TradeAmt" => "1")
    assert_match(/\A0\|/, response.body)
    assert_not @order.reload.paid?
    event = PaymentEvent.last
    assert_equal [ "notify", false, nil ], [ event.kind, event.verified, event.payment_id ]
  end

  test "簽章正確但金額不同：不出貨，提醒店家" do
    @trade.amount = 1
    post payment_notify_path("ecpay"), params: ecpay_paid
    assert_not @order.reload.paid?
    assert_match "不符", @order.attention_reason
  end

  test "用公開的測試金鑰偽造通知，騙不過正式的付款" do
    live_order, live_payment = live_ecpay_payment
    forged = PaymentSimulator::Payloads.ecpay_result(trade_for(live_payment))
    post payment_notify_path("ecpay"), params: forged
    assert_match(/\A0\|/, response.body)
    assert_not live_order.reload.paid?

    post payment_return_path("ecpay"), params: forged
    assert_redirected_to order_lookup_path
    get order_path(live_order)
    assert_redirected_to order_lookup_path(number: live_order.number), "偽造的導回不能拿到訂單"
  end

  test "切到正式收款之後，先前的測試付款還是收得到通知" do
    PaymentProvider.find_by!(code: "ecpay").tap { |provider| provider.assign_credentials(LIVE_ECPAY, test_mode: false) }.update!(test_mode: false)
    post payment_notify_path("ecpay"), params: ecpay_paid
    assert_equal "1|OK", response.body
    assert @order.reload.test?
  end

  test "正式模式下，綠界後台的模擬付款不出貨" do
    order, payment = live_ecpay_payment
    post payment_notify_path("ecpay"), params: live_signed(payment, simulated: "1")
    assert_equal "1|OK", response.body
    assert_not order.reload.paid?
    post payment_notify_path("ecpay"), params: live_signed(payment, simulated: "0")
    assert order.reload.paid?
    assert_not order.test?
  end

  test "取號結果由伺服器和瀏覽器各送一次，只寄一封信" do
    order = place_order(@variant, payment_choice: "ecpay:atm")
    payment, = start_payment(order, choice: "ecpay:atm")
    fields = PaymentSimulator::Payloads.ecpay_instructions(trade_for(payment))
    assert_enqueued_jobs 1, only: ActionMailer::MailDeliveryJob do
      post payment_instructions_path("ecpay"), params: fields
      assert_equal "1|OK", response.body
      post payment_instructions_return_path("ecpay"), params: fields
      assert_redirected_to order_path(order)
    end
    assert_equal "9103522175887271", payment.reload.virtual_account
    assert_equal 1, order.order_events.where("message LIKE ?", "%繳費資訊%").count
    follow_redirect!
    assert_select "body", /9103 ?5221 ?7588 ?7271/
  end

  test "顧客導回：看得到自己的訂單，其他人不行" do
    post payment_return_path("ecpay"), params: ecpay_paid
    assert_redirected_to order_path(@order, paid: 1)
    follow_redirect!
    assert_response :ok
    assert_select "body", /#{@order.number}/

    open_session do |stranger|
      stranger.get order_path(@order)
      stranger.assert_redirected_to order_lookup_path(number: @order.number)
      stranger.get status_order_path(@order)
      stranger.assert_response :see_other
    end
  end

  test "付款失敗導回訂單頁，可以再付一次" do
    post payment_return_path("ecpay"), params: PaymentSimulator::Payloads.ecpay_result(@trade, code: "10100058", message: "Pay Fail")
    assert_redirected_to order_path(@order)
    follow_redirect!
    assert_select "form[action=?]", order_payments_path(@order)
    assert_equal "failed", @payment.reload.status
  end

  test "藍新：解得開、檢查碼正確才認列" do
    order, payment = newebpay_payment
    fields = PaymentSimulator::Payloads.newebpay_result(PaymentSimulator.pay(trade_for(payment)))
    post payment_notify_path("newebpay"), params: fields.merge("TradeInfo" => fields["TradeInfo"].reverse)
    assert_response :bad_request
    post payment_notify_path("newebpay"), params: fields.merge("TradeSha" => "0" * 64)
    assert_response :bad_request
    assert_not order.reload.paid?

    post payment_notify_path("newebpay"), params: fields
    assert_response :ok
    assert order.reload.paid?
  end

  test "LINE Pay：用自己存的金額確認扣款，取消的訂單不扣" do
    order, payment = line_pay_payment
    query = { transactionId: payment.provider_trade_no, orderId: payment.merchant_trade_no }
    get payment_return_path("line_pay"), params: query.merge(orderId: "FORGED")
    assert_redirected_to order_lookup_path

    confirm = stub_request(:post, %r{/v4/payments/#{payment.provider_trade_no}/confirm})
      .with(body: { amount: order.total, currency: "TWD" }.to_json)
      .to_return(body: { returnCode: "0000", info: { payInfo: [] } }.to_json)
    get payment_return_path("line_pay"), params: query
    assert_redirected_to order_path(order, paid: 1)
    assert order.reload.paid?
    get payment_return_path("line_pay"), params: query
    assert_requested confirm, times: 1

    cancelled, late = line_pay_payment
    Orders::Cancel.call(cancelled, reason: "store")
    get payment_return_path("line_pay"), params: { transactionId: late.provider_trade_no, orderId: late.merchant_trade_no }
    assert_requested confirm, times: 1
    assert_not cancelled.reload.paid?
  end

  test "LINE Pay 沒有伺服器通知，其他金流沒設定時也不會出錯" do
    line_pay_payment
    post payment_notify_path("line_pay"), params: { transactionId: "1" }
    assert_response :bad_request
    PaymentProvider.where(code: "newebpay").update_all(credentials: nil)
    post payment_notify_path("newebpay"), params: { "TradeInfo" => "x" }
    assert_response :bad_request
    post "/payments/unknown/notify"
    assert_response :not_found
  end

  test "亂送的內容不會出錯，也不會留下卡號之類的資料" do
    [ {}, { "CheckMacValue" => [ "a" ] }, { "MerchantTradeNo" => { "a" => "b" } }, { "RtnCode" => "1", "CheckMacValue" => "X" * 5000 } ].each do |fields|
      post payment_notify_path("ecpay"), params: fields
      assert_response :ok
      assert_match(/\A0\|/, response.body)
    end
    post payment_notify_path("ecpay"), params: ecpay_paid
    assert_equal [ "••••", "••••", "••••" ], PaymentEvent.last.payload.values_at("card4no", "card6no", "CheckMacValue").map { |value| value.first(4) }
  end

  test "商店關閉時仍然收得到付款結果" do
    StoreSetting.current.update!(open: false)
    post payment_notify_path("ecpay"), params: ecpay_paid
    assert_equal "1|OK", response.body
    post payment_return_path("ecpay"), params: ecpay_paid
    follow_redirect!
    assert_response :ok
  end

  test "同一個來源送太多次會被擋" do
    300.times { post payment_notify_path("ecpay") }
    post payment_notify_path("ecpay")
    assert_response :too_many_requests
  end

  private
    def ecpay_paid = PaymentSimulator::Payloads.ecpay_result(PaymentSimulator.pay(@trade))

    def live_ecpay_payment
      provider = PaymentProvider.find_by!(code: "ecpay")
      provider.assign_credentials(LIVE_ECPAY, test_mode: false)
      provider.update!(test_mode: false)
      order = place_order(@variant)
      payment, = start_payment(order)
      assert_not payment.test_mode?
      [ order, payment ]
    end

    def live_signed(payment, simulated:)
      fields = { "MerchantID" => LIVE_ECPAY["merchant_id"], "MerchantTradeNo" => payment.merchant_trade_no, "RtnCode" => "1", "RtnMsg" => "交易成功", "TradeNo" => "2612250000000001",
        "TradeAmt" => payment.amount.to_s, "PaymentDate" => "2026/12/25 12:00:00", "PaymentType" => "Credit_CreditCard", "SimulatePaid" => simulated }
      fields.merge("CheckMacValue" => Gateways::Ecpay.check_mac_value(fields, LIVE_ECPAY["hash_key"], LIVE_ECPAY["hash_iv"]))
    end

    def newebpay_payment
      order = place_order(@variant, payment_choice: "newebpay:credit")
      [ order, start_payment(order, choice: "newebpay:credit").first ]
    end

    def line_pay_payment
      order = place_order(@variant, payment_choice: "line_pay:line_pay")
      stub_request(:post, %r{/v4/payments/request}).to_return(body: { returnCode: "0000", info: { transactionId: SecureRandom.random_number(10**18), paymentUrl: { web: "https://sandbox-web-pay.line.me/web/payment/wait" } } }.to_json)
      [ order, start_payment(order, choice: "line_pay:line_pay").first ]
    end
end
