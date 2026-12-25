require "test_helper"

class NewebpayTest < ActiveSupport::TestCase
  KEY = "12345678901234567890123456789012"
  IV = "1234567890123456"
  PLAIN = "MerchantID=3430112&RespondType=JSON&TimeStamp=1485232229&Version=1.4&MerchantOrderNo=S_1485232229&Amt=40&ItemDesc=UnitTest"
  CIPHER = "ff91c8aa01379e4de621a44e5f11f72e4d25bdb1a18242db6cef9ef07d80b0165e476fd1d9acaa53170272c82d122961e1a0700a7427cfa1cf90db7f6d6593bbc93102a4d4b9b66d9974c13c31a7ab4bba1d4e0790f0cbbbd7ad64c6d3c8012a601ceaa808bff70f94a8efa5a4f984b9d41304ffd879612177c622f75f4214fa"

  setup do
    @gateway = Gateways::Newebpay.new(credentials: Factories::NEWEBPAY, test_mode: true)
  end

  # 官方手冊的範例
  test "加密與雜湊與官方範例一致" do
    assert_equal CIPHER, @gateway.encrypt(PLAIN)
    assert_equal "EA0A6CC37F40C1EA5692E7CBB8AE097653DF3E91365E6A9CD7E91312413C7BB8", @gateway.trade_sha(CIPHER)
    assert_equal PLAIN, @gateway.decrypt(CIPHER)
  end

  # 藍新以 32 bytes 補齊，補齊長度會超過 16
  test "解得開補齊長度超過 16 的密文" do
    (1..40).each do |length|
      plain = "x" * length
      pad = 32 - (length % 32)
      cipher = OpenSSL::Cipher.new("aes-256-cbc").encrypt
      cipher.padding = 0
      cipher.key = KEY
      cipher.iv = IV
      hex = (cipher.update(plain + pad.chr * pad) + cipher.final).unpack1("H*")
      assert_equal plain, @gateway.decrypt(hex)
    end
  end

  test "密文或檢查碼被改就拒收" do
    order = place_order(create_product.variants.first, payment_choice: "newebpay:credit")
    payment, = start_payment(order, choice: "newebpay:credit")
    fields = PaymentSimulator::Payloads.newebpay_result(trade_for(payment))
    result = @gateway.parse_notification(fields)
    assert_equal :paid, result.outcome
    assert_equal payment.amount, result.amount
    assert_equal "1111", result.card_last4
    assert_in_delta Time.current, result.paid_at, 5

    tampered = fields["TradeInfo"].dup.tap { |info| info[0] = info[0] == "0" ? "1" : "0" }
    assert_raises(Gateways::InvalidSignature) { @gateway.parse_notification(fields.merge("TradeInfo" => tampered)) }
    assert_raises(Gateways::InvalidSignature) { @gateway.parse_notification(fields.merge("TradeSha" => "A" * 64)) }
    assert_raises(Gateways::InvalidSignature) { @gateway.parse_notification({}) }
  end

  test "別家商店的合法密文也拒收" do
    enable_provider("newebpay")
    other = Gateways::Newebpay.new(credentials: Factories::NEWEBPAY.merge("merchant_id" => "MS999999999"), test_mode: true)
    trade = PaymentSimulator.open(provider: "newebpay", number: "X1", amount: 10, method: "credit", urls: {})
    fields = PaymentSimulator::Payloads.newebpay_result(trade)
    assert_raises(Gateways::InvalidSignature) { other.parse_notification(fields) }
  end

  # 藍新前面的防護會擋掉 Ruby 預設的名稱，直接回 403
  test "查詢時報自己的名稱，不用 Ruby 預設的" do
    query = stub_request(:post, "https://ccore.newebpay.com/API/QueryTradeInfo").with(headers: { "User-Agent" => Gateways::Http::USER_AGENT })
      .to_return(body: { Status: "TRA10021", Message: "查無" }.to_json)
    @gateway.check
    assert_requested query
    assert_no_match(/ruby/i, Gateways::Http::USER_AGENT)
  end

  test "測試連線：查無交易代表金鑰正確" do
    stub_request(:post, "https://ccore.newebpay.com/API/QueryTradeInfo").to_return(body: { Status: "TRA10021", Message: "查無" }.to_json)
    assert_match "金鑰正確", @gateway.check

    stub_request(:post, "https://ccore.newebpay.com/API/QueryTradeInfo").to_return(body: { Status: "TRA10054", Message: "" }.to_json)
    error = assert_raises(Gateways::Rejected) { @gateway.check }
    assert_match "HashKey", error.message
  end
end
