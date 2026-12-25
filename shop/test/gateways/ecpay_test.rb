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

  # 在同一個測試站真的刷了一筆之後送回來的付款結果，也是原文
  REAL_PAID = "AlipayID=&AlipayTradeNo=&amount=600&ATMAccBank=&ATMAccNo=&auth_code=777777&card4no=2222&card6no=431195&CustomField1=&CustomField2=&" \
    "CustomField3=&CustomField4=&eci=0&ExecTimes=&Frequency=&gwsr=14875168&MerchantID=3002607&MerchantTradeNo=261226UQNTC01IM10&PayFrom=&" \
    "PaymentDate=2026%2F12%2F26+00%3A00%3A50&PaymentNo=&PaymentType=Credit_CreditCard&PaymentTypeChargeFee=16&PeriodAmount=&PeriodType=&" \
    "process_date=2026%2F12%2F26+00%3A00%3A50&red_dan=0&red_de_amt=0&red_ok_amt=0&red_yet=0&RtnCode=1&RtnMsg=Succeeded&SimulatePaid=0&staed=0&" \
    "stage=0&stast=0&StoreID=&TenpayTradeNo=&TotalSuccessAmount=&TotalSuccessTimes=&TradeAmt=600&TradeDate=2026%2F12%2F26+00%3A00%3A31&" \
    "TradeNo=2612260000312193&WebATMAccBank=&WebATMAccNo=&WebATMBankName=&" \
    "CheckMacValue=4B6B4D671CFC84990C1925D03E5AEC1863D2BAC101F50FBE6D45E46E4966C993".freeze

  test "讀得懂綠界真正的付款結果，被改過就拒收" do
    fields = Rack::Utils.parse_query(REAL_PAID)
    result = @gateway.parse_notification(fields)
    assert_equal [ :paid, 600, "2612260000312193", "Credit_CreditCard", "2222", "777777" ],
      [ result.outcome, result.amount, result.provider_trade_no, result.channel, result.card_last4, result.auth_code ]
    assert_equal "2026-12-26 00:00:50", result.paid_at.in_time_zone("Asia/Taipei").strftime("%F %T")
    assert_not result.simulated
    assert_raises(Gateways::InvalidSignature) { @gateway.parse_notification(fields.merge("TradeAmt" => "60")) }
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

  test "剛刷完只退一部分：還沒關帳就先關帳，再退刷" do
    calls = answer_refunds("error_amount_R", nil, nil)
    assert_equal "#{@trade.trade_no}-R", @gateway.refund(paid_payment, 100).reference
    assert_equal [ "R 100", "C 600", "R 100" ], calls
  end

  test "已經退過一部分的不再重送關帳" do
    calls = answer_refunds("error_amount_R")
    error = assert_raises(Gateways::Rejected) { @gateway.refund(paid_payment(refunded_amount: 300), 400) }
    assert_equal [ "R 400" ], calls
    assert_match "能退的金額不夠", error.message
  end

  test "全額退款依照關帳的階段換做法" do
    { [ nil ] => %w[R], [ "error_amount_R", nil ] => %w[R N], [ "error_amount_R", "error_closed", nil, nil ] => %w[R N E N] }.each do |answers, actions|
      calls = answer_refunds(*answers)
      assert_equal "#{@trade.trade_no}-#{actions.last}", @gateway.refund(paid_payment, 600).reference
      assert_equal actions.map { |action| "#{action} 600" }, calls
    end
  end

  test "怎麼退都被拒絕時，說得出真正的原因" do
    answer_refunds("error_nopay", "error_nopay", "error_nopay")
    assert_match "沒有可以退的款項", assert_raises(Gateways::Rejected) { @gateway.refund(paid_payment, 600) }.message

    answer_refunds("error_no_balance", "error_closed", "error_cancleclose")
    message = assert_raises(Gateways::Rejected) { @gateway.refund(paid_payment, 600) }.message
    assert_match "error_no_balance", message
    assert_match "餘額", message

    answer_refunds("error_amount_R", nil, "error_amount_R")
    assert_match(/\A綠界那邊能退的金額不夠/, assert_raises(Gateways::Rejected) { @gateway.refund(paid_payment, 100) }.message)
  end

  test "做到一半才被拒絕：這件事最要緊，蓋過前面的原因" do
    calls = answer_refunds("error_no_balance", "error_closed", nil, "error_nopay")
    error = assert_raises(Gateways::Rejected) { @gateway.refund(paid_payment, 600) }
    assert_equal 4, calls.size
    assert_match "已經取消關帳，但放棄授權沒有成功", error.message
  end

  test "正式環境在每天關帳的時段不送出退款" do
    live = Gateways::Ecpay.new(credentials: Factories::ECPAY, test_mode: false)
    payment = paid_payment
    calls = answer_refunds(nil, nil)
    travel_to(Time.find_zone("Asia/Taipei").local(2026, 3, 2, 20, 20)) do
      assert_match "20:30 以後", assert_raises(Gateways::Rejected) { live.refund(payment, 600) }.message
      assert_empty calls
      assert @gateway.refund(payment, 600).reference, "測試環境不會真的關帳，隨時可以退"
    end
    travel_to(Time.find_zone("Asia/Taipei").local(2026, 3, 2, 20, 31)) { assert live.refund(payment, 600).reference }
  end

  test "模擬金流的退款跟綠界一樣：分幾次退完，超過就拒絕" do
    payment = paid_payment
    stub_request(:post, /DoAction/).to_return do |request|
      { body: PaymentSimulator::Api.call("/__simulator/ecpay/CreditDetail/DoAction", URI.decode_www_form(request.body).to_h) }
    end
    [ 100, 200, 300 ].each do |amount|
      @gateway.refund(payment, amount)
      payment.update!(refunded_amount: payment.refunded_amount + amount)
    end
    assert_equal 600, @trade.refunded
    assert_raises(Gateways::Rejected) { @gateway.refund(payment, 1) }
  end

  test "顧客在綠界頁面改用錢包付款：認得是哪一種，不當成刷卡退" do
    { "DigitalPayment_Jkopay" => "街口支付", "DigitalPayment_IPASS" => "iPASS MONEY", "TWQR_OPAY" => "TWQR 行動支付" }.each do |channel, label|
      payment = paid_payment(channel:)
      assert_equal label, payment.method_label
      assert_not payment.refundable_online?
      assert_equal "manual", assert_raises(Gateways::Rejected) { @gateway.refund(payment, 600) }.code
    end
    card = paid_payment(channel: "Credit_CreditCard")
    assert_equal [ "信用卡", true ], [ card.method_label, card.refundable_online? ]
  end

  test "逾時不當成失敗" do
    stub_request(:post, /payment-stage/).to_timeout
    order = place_order(create_product.variants.first)
    payment, = start_payment(order)
    assert_raises(Gateways::Error) { @gateway.query(payment) }

    stub_request(:post, /payment-stage/).to_raise(Net::ReadTimeout)
    assert_raises(Gateways::OutcomeUnknown) { @gateway.query(payment) }
  end

  private
    # 一筆 600 元、已經付款的刷卡
    def paid_payment(**attributes)
      @paid ||= start_payment(place_order(create_product(price: 500).variants.first)).first
      @trade ||= trade_for(@paid)
      @paid.update!(status: "paid", provider_trade_no: @trade.trade_no, refunded_amount: 0, channel: "Credit_CreditCard", **attributes)
      @paid
    end

    # 依序回答每一次退款呼叫（nil 代表成功），回傳實際送出的動作與金額
    def answer_refunds(*errors)
      paid_payment
      calls = []
      stub_request(:post, /DoAction/).to_return do |request|
        fields = URI.decode_www_form(request.body).to_h
        calls << "#{fields["Action"]} #{fields["TotalAmount"]}"
        { body: PaymentSimulator::Payloads.ecpay_action_reply(@trade, errors.shift) }
      end
      calls
    end
end
