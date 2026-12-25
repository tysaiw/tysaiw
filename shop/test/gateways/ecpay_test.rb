require "test_helper"

class EcpayTest < ActiveSupport::TestCase
  setup do
    @gateway = Gateways::Ecpay.new(credentials: Factories::ECPAY, test_mode: true)
  end

  # 官方文件的範例，用來確認演算法一字不差
  test "檢查碼與官方範例一致" do
    params = {
      "TradeDesc" => "促銷方案", "PaymentType" => "aio", "MerchantTradeDate" => "2023/03/12 15:30:23", "MerchantTradeNo" => "ecpay20230312153023",
      "MerchantID" => "3002607", "ReturnURL" => "https://www.ecpay.com.tw/receive.php", "ItemName" => "Apple iphone 15",
      "TotalAmount" => "30000", "ChoosePayment" => "ALL", "EncryptType" => "1"
    }
    assert_equal "6C51C9E6888DE861FD62FB1DD17029FC742634498FD813DC43D4243B5685B840",
      Gateways::Ecpay.check_mac_value(params, "pwFHCqoQZGmho4w6", "EkRm7iFT261dpevs")
  end

  test "通知被改過任何一個欄位就拒收" do
    order = place_order(create_product.variants.first)
    payment, = start_payment(order)
    fields = PaymentSimulator::Payloads.ecpay_result(trade_for(payment))
    assert_equal :paid, @gateway.parse_notification(fields).outcome

    assert_raises(Gateways::InvalidSignature) { @gateway.parse_notification(fields.merge("TradeAmt" => "1")) }
    assert_raises(Gateways::InvalidSignature) { @gateway.parse_notification(fields.merge("RtnCode" => "1", "MerchantTradeNo" => "OTHER")) }
    assert_raises(Gateways::InvalidSignature) { @gateway.parse_notification(fields.except("CheckMacValue")) }
    assert_raises(Gateways::InvalidSignature) { @gateway.parse_notification(fields.merge("Extra" => "x")) }
  end

  test "跳轉表單帶著正確簽章，而且不外洩金鑰" do
    order = place_order(create_product.variants.first)
    payment, redirect = start_payment(order)

    assert redirect.form?
    assert_equal "https://payment-stage.ecpay.com.tw/Cashier/AioCheckOut/V5", redirect.url
    fields = redirect.fields
    assert_equal payment.merchant_trade_no, fields["MerchantTradeNo"]
    assert_match(/\A[A-Za-z0-9]{1,20}\z/, fields["MerchantTradeNo"])
    assert_equal order.total.to_s, fields["TotalAmount"]
    assert_equal Gateways::Ecpay.check_mac_value(fields, "pwFHCqoQZGmho4w6", "EkRm7iFT261dpevs"), fields["CheckMacValue"]
    assert_not_includes fields.values.join, "pwFHCqoQZGmho4w6"
    assert fields["ItemName"].length <= 200
  end

  test "ATM 取號結果" do
    order = place_order(create_product.variants.first, payment_choice: "ecpay:atm")
    payment, redirect = start_payment(order, choice: "ecpay:atm")
    assert_equal "ATM", redirect.fields["ChoosePayment"]
    assert_equal "3", redirect.fields["ExpireDate"]

    result = @gateway.parse_instructions(PaymentSimulator::Payloads.ecpay_instructions(trade_for(payment)))
    assert_equal :awaiting, result.outcome
    assert_equal "812", result.bank_code
    assert_equal "9103522175887271", result.virtual_account
    assert_equal 23, result.pay_before.hour
  end

  # 從綠界測試站實際收到的回應，一個字都沒改。值沒有做網址編碼，用標準方式解碼會失敗
  REAL_QUERY = "AlipayID=&AlipayTradeNo=&amount=&ATMAccBank=&ATMAccNo=&auth_code=&card4no=&card6no=&CustomField1=&CustomField2=&CustomField3=&" \
    "CustomField4=&eci=&ExecTimes=&Frequency=&gwsr=&HandlingCharge=26&ItemName=訂單 261225-QWUVW&MerchantID=3002607&MerchantTradeNo=261225QWUVW01JJJS&" \
    "PayFrom=&PaymentDate=&PaymentNo=LLL26359186193&PaymentType=CVS_CVS&PaymentTypeChargeFee=26&PeriodAmount=&PeriodType=&process_date=&red_dan=&" \
    "red_de_amt=&red_ok_amt=&red_yet=&staed=&stage=&stast=&StoreID=&TenpayTradeNo=&TotalSuccessAmount=&TotalSuccessTimes=&TradeAmt=800&" \
    "TradeDate=2026/12/25 18:30:37&TradeNo=2612251830371293&TradeStatus=0&WebATMAccBank=&WebATMAccNo=&WebATMBankName=&" \
    "CheckMacValue=9BB9C552D851EE43CFD2D95F93D69EA5DDCEAAF2AC1726E034C28B0740C5DD51".freeze

  test "讀得懂綠界真正的查詢回應，被改過就拒收" do
    payment = Payment.new(merchant_trade_no: "261225QWUVW01JJJS")
    stub_request(:post, /QueryTradeInfo/).to_return({ body: REAL_QUERY }, { body: REAL_QUERY.sub("TradeStatus=0", "TradeStatus=1") })
    result = @gateway.query(payment)
    assert_equal [ :pending, 800, "2612251830371293", "CVS_CVS" ], [ result.outcome, result.amount, result.provider_trade_no, result.channel ]
    assert_raises(Gateways::InvalidSignature) { @gateway.query(payment) }
  end

  test "測試連線成功與金鑰錯誤" do
    reply = PaymentSimulator::Payloads
    enable_provider("ecpay")
    stub_request(:post, "https://payment-stage.ecpay.com.tw/Cashier/QueryTradeInfo/V5")
      .to_return(body: reply.ecpay_text("MerchantTradeNo" => "", "TradeAmt" => "0", "TradeStatus" => "10200047"))
    assert_match "金鑰正確", @gateway.check

    stub_request(:post, "https://payment-stage.ecpay.com.tw/Cashier/QueryTradeInfo/V5").to_return(body: "0|CheckMacValue Error")
    assert_raises(Gateways::Rejected) { @gateway.check }
  end

  test "逾時不當成失敗" do
    stub_request(:post, /payment-stage/).to_timeout
    order = place_order(create_product.variants.first)
    payment, = start_payment(order)
    assert_raises(Gateways::Error) { @gateway.query(payment) }

    stub_request(:post, /payment-stage/).to_raise(Net::ReadTimeout)
    assert_raises(Gateways::OutcomeUnknown) { @gateway.query(payment) }
  end
end
