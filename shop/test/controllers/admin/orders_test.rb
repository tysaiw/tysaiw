require "test_helper"

module Admin
  class OrdersTest < ActionDispatch::IntegrationTest
    setup do
      @variant = create_product(stock: 5).variants.first
      @order = place_order(@variant, quantity: 2, customer_note: "=HYPERLINK(\"http://evil.example\",\"按我\")")
      @payment, = start_payment(@order)
    end

    test "從待付款到送達：查詢、收款、出貨、改單號、送達" do
      sign_in(role: "manager")
      stub_request(:post, /QueryTradeInfo/).to_raise(Net::ReadTimeout)
      post query_payments_admin_order_path(@order)
      assert_match(/沒有回覆/, flash[:alert])
      post ship_admin_order_path(@order), params: { carrier: "黑貓", tracking_number: "1234" }
      assert_predicate flash[:alert], :present?

      pay
      assert_enqueued_jobs(1, only: ActionMailer::MailDeliveryJob) { post ship_admin_order_path(@order), params: { carrier: "黑貓", tracking_number: "1234", notify: "1" } }
      post ship_admin_order_path(@order), params: { carrier: "黑貓", tracking_number: "5678" }
      assert_equal [ "shipped", "5678" ], [ @order.reload.fulfillment_status, @order.tracking_number ]
      post deliver_admin_order_path(@order)
      assert_equal :completed, @order.reload.state
      post cancel_admin_order_path(@order), params: { reason: "store" }
      assert_match(/退款/, flash[:alert])
    end

    test "退款：分次退、不能超過、可以選擇放回庫存" do
      sign_in(role: "manager")
      pay
      refund = stub_request(:post, /DoAction/).to_return(body: "RtnCode=1&TradeNo=9&RtnMsg=OK")
      post admin_order_refunds_path(@order), params: { payment_id: @payment.id, amount: "360", reason: "瑕疵" }
      assert_equal [ "partially_refunded", 360 ], [ @order.reload.payment_status, @order.refunded_total ]
      [ "99999", "0", "-5", "abc" ].each { |amount| post admin_order_refunds_path(@order), params: { payment_id: @payment.id, amount: } }
      assert_requested refund, times: 1
      post admin_order_refunds_path(@order), params: { payment_id: @payment.id, amount: "1,100", reason: "退貨", restock: "1" }
      assert_equal [ "refunded", 5 ], [ @order.reload.payment_status, @variant.reload.on_hand ]
    end

    test "顧客在金流頁面改用錢包付款：畫面說明要到金流後台退，這裡只登記" do
      sign_in(role: "manager")
      pay
      @payment.update!(channel: "DigitalPayment_Jkopay")
      get admin_order_path(@order)
      assert_select ".payment-row", /街口支付/

      refund = stub_request(:post, /DoAction/)
      post admin_order_refunds_path(@order), params: { payment_id: @payment.id, amount: "360" }
      assert_not_requested refund
      assert_equal [ true, "succeeded" ], @order.refunds.last.values_at(:manual, :status)
    end

    test "不能拿別張訂單的付款來退" do
      sign_in(role: "manager")
      pay
      other = place_order(@variant)
      post admin_order_refunds_path(other), params: { payment_id: @payment.id, amount: "100" }
      assert_response :not_found
    end

    test "匯出的內容不會被 Excel 當成公式執行" do
      sign_in(role: "manager")
      pay
      get export_admin_orders_path, params: { status: "test" }
      assert_equal "text/csv", response.media_type
      body = response.body.dup.force_encoding("UTF-8")
      assert body.start_with?("\uFEFF")
      row = CSV.parse(body.delete_prefix("\uFEFF"), headers: true).first
      assert_equal "'=HYPERLINK(\"http://evil.example\",\"按我\")", row["顧客備註"]
      assert_equal [ @order.number, "0912-345-678" ], row.values_at("訂單編號", "電話")
      assert AuditLog.exists?(action: "order.exported")
      [ "=1+1", "+1", "-1", "@A1", "\t=1", " =1", "＝1+1", "＠A1" ].each { |value| assert_equal "'", Orders::Export.safe(value).first, value.inspect }
      [ "王小明", "0912-345-678", "A-1", "" ].each { |value| assert_equal value, Orders::Export.safe(value) }

      get export_admin_orders_path, params: { from: "2026-13-45" }
      assert_match(/日期/, flash[:alert])
    end

    test "搜尋完整的 Email 或電話找得到訂單，部分的找不到" do
      sign_in(role: "manager")
      { @order.number.first(9) => 1, "BUYER@example.com" => 1, "0912-345-678" => 1, "buyer@" => 0, "0912" => 0, "%" => 0 }.each do |term, count|
        get admin_orders_path, params: { q: term }
        assert_select "a[href=?]", admin_order_path(@order), { minimum: count, maximum: count.zero? ? 0 : 3 }, term
      end
    end

    test "登記匯款：金額不對不收，收了就扣庫存" do
      sign_in(role: "manager")
      post mark_paid_admin_order_path(@order), params: { amount: "1" }
      assert_not @order.reload.paid?
      post mark_paid_admin_order_path(@order), params: { amount: @order.total.to_s, note: "末五碼 12345" }
      assert @order.reload.paid?
      assert_equal 3, @variant.reload.on_hand
    end

    private
      def pay
        Payments::Apply.call(@payment, Gateways::Result.new(outcome: :paid, merchant_trade_no: @payment.merchant_trade_no, amount: @payment.amount, provider_trade_no: "T1"))
      end
  end
end
