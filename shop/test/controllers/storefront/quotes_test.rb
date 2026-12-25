require "test_helper"

module Storefront
  class QuotesTest < ActionDispatch::IntegrationTest
    setup do
      enable_provider("ecpay")
      @painting = create_original(title: "無題", price: 0, price_on_request: true)
      post product_inquiries_path(@painting), params: { inquiry: { name: "林小姐", email: "Lin@Example.com", phone: "0922333444", message: "想請問價格" } }
      @inquiry = Inquiry.last
      @quote = @inquiry.quotes.create!(variant: @painting.variants.first, price: 88_000, shipping_fee: 2000, expires_at: 3.days.from_now)
    end

    test "詢價 → 報價 → 付款 → 成交，原作賣出" do
      get quote_path(token: @quote.token)
      assert_response :ok
      assert_select "input[name='checkout_form[customer_name]'][value='林小姐']"
      assert_difference("Order.count") { pay }
      order = Order.last
      assert_equal [ 90_000, @quote.id ], [ order.total, order.quote_id ]

      Payments::Apply.call(order.payments.last, Gateways::Result.new(outcome: :paid, merchant_trade_no: order.payments.last.merchant_trade_no, amount: 90_000, provider_trade_no: "T1"))
      assert_equal "won", @inquiry.reload.status
      assert_equal :sold, @painting.reload.original_state
      get quote_path(token: @quote.token)
      assert_select "form button", { text: /送出訂單/, count: 0 }
    end

    # no-referrer 會讓瀏覽器在送出表單時帶 Origin: null，然後被 CSRF 檢查擋下來
    test "報價頁的網址不外流，表單也送得出去" do
      get quote_path(token: @quote.token)
      assert_equal "strict-origin", response.headers["Referrer-Policy"]
      assert_equal "no-store", response.headers["Cache-Control"]
      assert_select "meta[name=robots][content=noindex]"
    end

    test "過期、撤回、改網址都不能付款" do
      get quote_path(token: "#{@quote.token[0..-2]}x")
      assert_response :not_found
      @quote.update!(revoked_at: Time.current)
      assert_no_difference("Order.count") { pay }
      @quote.update!(revoked_at: nil)
      travel(4.days) { assert_no_difference("Order.count") { pay } }
    end

    test "同一份報價付兩次只成立一張" do
      assert_difference("Order.count", 1) { 2.times { pay } }
    end

    test "機器人填的詢價不會進後台，太頻繁會被擋" do
      assert_no_difference("Inquiry.count") do
        post product_inquiries_path(@painting), params: { website: "http://spam.example", inquiry: { name: "a", email: "a@example.com" } }
        assert_redirected_to product_path(@painting, sent: 1, anchor: "inquiry")
      end
      5.times { post product_inquiries_path(@painting), params: { inquiry: { name: "", email: "" } } }
      assert_response :too_many_requests
    end

    private
      def pay
        form = { customer_name: "林小姐", email: "lin@example.com", phone: "0922333444", city: "臺中市", district: "西區", address_line: "示範路 88 號",
          invoice_type: "personal", payment_choice: "ecpay:credit", agreed: "1", expected_total: 90_000 }
        post quote_path(token: @quote.token), params: { checkout_form: form }
      end
  end
end
