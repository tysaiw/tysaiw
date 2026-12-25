require "test_helper"

class LinePayTest < ActiveSupport::TestCase
  BASE = "https://sandbox-api-pay.line.me"

  setup do
    @gateway = Gateways::LinePay.new(credentials: Factories::LINE_PAY, test_mode: true)
    @order = place_order(create_product.variants.first, payment_choice: "line_pay:line_pay")
  end

  def open_payment(url: "https://sandbox-web-pay.line.me/web/payment/wait?x=1")
    stub_request(:post, "#{BASE}/v4/payments/request")
      .to_return(body: { returnCode: "0000", info: { transactionId: 2021123456789012345, paymentUrl: { web: url } } }.to_json)
    start_payment(@order, choice: "line_pay:line_pay")
  end

  test "建立付款時簽章涵蓋整個內文" do
    payment, redirect = open_payment
    assert_equal "2021123456789012345", payment.reload.provider_trade_no
    assert_not redirect.form?

    assert_requested(:post, "#{BASE}/v4/payments/request") do |request|
      nonce = request.headers["X-Line-Authorization-Nonce"]
      secret = Factories::LINE_PAY["channel_secret"]
      expected = Base64.strict_encode64(OpenSSL::HMAC.digest("SHA256", secret, "#{secret}/v4/payments/request#{request.body}#{nonce}"))
      request.headers["X-Line-Authorization"] == expected && JSON.parse(request.body)["amount"] == @order.total
    end
  end

  test "付款網址不是 line.me 就不跳轉" do
    assert_raises(Payments::StartFailed) { open_payment(url: "https://evil.example/line.me/") }
  end

  test "確認付款用自己存的金額" do
    payment, = open_payment
    stub_request(:post, "#{BASE}/v4/payments/2021123456789012345/confirm")
      .with(body: { amount: @order.total, currency: "TWD" }.to_json)
      .to_return(body: { returnCode: "0000", info: { payInfo: [ { method: "CREDIT_CARD", amount: @order.total, maskedCreditCardNumber: "************1234" } ] } }.to_json)
    result = @gateway.confirm(payment.reload)
    assert_equal :paid, result.outcome
    assert_equal "1234", result.card_last4
  end

  test "確認逾時改查明細，查不到就留待對帳" do
    payment, = open_payment
    stub_request(:post, %r{/confirm\z}).to_raise(Net::ReadTimeout)
    stub_request(:get, %r{/v4/payments\?transactionId=}).to_return(body: { returnCode: "1150" }.to_json)
    assert_equal :pending, @gateway.confirm(payment.reload).outcome

    stub_request(:get, %r{/v4/payments\?transactionId=}).to_return(body: { returnCode: "0000", info: [ {
      transactionId: 2021123456789012345, orderId: payment.merchant_trade_no, payStatus: "CAPTURE", transactionDate: "2026-12-25T01:00:00Z",
      payInfo: [ { method: "BALANCE", amount: @order.total } ], packages: [ { id: "1", amount: @order.total } ]
    } ] }.to_json)
    result = @gateway.confirm(payment)
    assert_equal :paid, result.outcome
    assert_equal @order.total, result.amount
  end

  test "明細的訂單編號不符就不採用" do
    payment, = open_payment
    stub_request(:get, %r{/v4/payments\?transactionId=}).to_return(body: { returnCode: "0000", info: [ {
      transactionId: 2021123456789012345, orderId: "OTHER", payStatus: "CAPTURE", packages: [ { amount: 1 } ]
    } ] }.to_json)
    stub_request(:get, %r{/check\z}).to_return(body: { returnCode: "0000" }.to_json)
    assert_equal :pending, @gateway.query(payment.reload).outcome
  end
end
