# 模擬金流：在本機扮演綠界、藍新與 LINE Pay，用同一套簽章規則回應。
# 只有開發與測試環境會載入（見 config/initializers/payment_simulator.rb）。
module PaymentSimulator
  Trade = Struct.new(:provider, :number, :trade_no, :amount, :method, :status, :urls, :refunded, :paid_at, :stage, keyword_init: true) do
    def paid? = status == "paid"
    def offline? = method.in?(%w[atm cvs barcode])
  end

  TRADES = {} unless const_defined?(:TRADES, false)

  class << self
    attr_accessor :active

    def install!
      Gateways::Http.singleton_class.prepend(FakeHttp)
      [ Gateways::Ecpay, Gateways::Newebpay, Gateways::LinePay ].each { |gateway| gateway.prepend(LocalHost) }
      self.active = true
    end

    def reset! = TRADES.clear
    def find(number) = TRADES.fetch(number)
    def gateway(code) = PaymentProvider.find_by!(code:).gateway(test_mode: true)

    def open(provider:, number:, amount:, method:, urls:)
      TRADES[number] = Trade.new(provider:, number:, amount:, method:, urls:, status: "created", refunded: 0,
        trade_no: "#{Time.current.strftime("%y%m%d%H%M%S")}#{SecureRandom.random_number(10**8).to_s.rjust(8, "0")}")
    end

    def pay(trade) = trade.tap { trade.status = "paid"; trade.paid_at = Time.current }
  end

  # 主機改成本機路徑，瀏覽器表單會送到下面的 App，伺服器對伺服器的呼叫由 FakeHttp 直接回應
  module LocalHost
    private
      def host = PaymentSimulator.active ? "/__simulator/#{self.class.code}" : super
      def trusted_payment_url?(url) = PaymentSimulator.active ? url.start_with?("/__simulator/") : super
  end

  module FakeHttp
    def post_form(url, fields, **options) = PaymentSimulator.active ? Api.call(url, fields) : super
    def post_json(url, body, **options) = PaymentSimulator.active ? Api.call(url, JSON.parse(body)) : super
    def get(url, **options) = PaymentSimulator.active ? Api.call(url, nil) : super
  end

  # 綠界與藍新的回傳內容
  module Payloads
    module_function

    def ecpay_sign(fields)
      credentials = PaymentProvider.find_by!(code: "ecpay").credentials_for(true)
      signed = fields.merge("MerchantID" => credentials["merchant_id"]).transform_values(&:to_s)
      signed.merge("CheckMacValue" => Gateways::Ecpay.check_mac_value(signed, credentials["hash_key"], credentials["hash_iv"]))
    end

    # 綠界主動查詢的回應：值不做網址編碼，品名的中文與空白都是原樣
    def ecpay_text(fields)
      ecpay_sign({ "ItemName" => "訂單 #{fields["MerchantTradeNo"]}", "PaymentDate" => "" }.merge(fields)).map { |key, value| "#{key}=#{value}" }.join("&")
    end

    def ecpay_action_reply(trade, error = nil)
      result = error ? "RtnCode=10000002&RtnMsg=更新失敗.(#{error})" : "RtnCode=1&RtnMsg=Succeeded."
      "MerchantID=3002607&Merchant=3002607&MerchantTradeNo=#{trade.number}&TradeNo=#{trade.trade_no}&#{result}"
    end

    def ecpay_result(trade, code: "1", message: "交易成功", simulated: "0")
      ecpay_sign("MerchantTradeNo" => trade.number, "StoreID" => "", "RtnCode" => code, "RtnMsg" => message, "TradeNo" => trade.trade_no,
        "TradeAmt" => trade.amount, "PaymentDate" => (trade.paid_at || Time.current).strftime("%Y/%m/%d %H:%M:%S"), "PaymentType" => "Credit_CreditCard",
        "PaymentTypeChargeFee" => "0", "TradeDate" => Time.current.strftime("%Y/%m/%d %H:%M:%S"), "SimulatePaid" => simulated,
        "card4no" => "2222", "card6no" => "431195", "auth_code" => "777777", "gwsr" => "12345678")
    end

    def ecpay_instructions(trade)
      specific =
        case trade.method
        when "atm" then { "RtnCode" => "2", "PaymentType" => "ATM_TAISHIN", "BankCode" => "812", "vAccount" => "9103522175887271", "ExpireDate" => 3.days.from_now.strftime("%Y/%m/%d") }
        when "cvs" then { "RtnCode" => "10100073", "PaymentType" => "CVS_CVS", "PaymentNo" => "LLL22251222222", "ExpireDate" => 3.days.from_now.strftime("%Y/%m/%d %H:%M:%S") }
        else { "RtnCode" => "10100073", "PaymentType" => "BARCODE_BARCODE", "Barcode1" => "1105296EA", "Barcode2" => "2612345678901234", "Barcode3" => "052945000001200", "ExpireDate" => 3.days.from_now.strftime("%Y/%m/%d %H:%M:%S") }
        end
      ecpay_sign({ "MerchantTradeNo" => trade.number, "RtnMsg" => "Get VirtualAccount Succeeded", "TradeNo" => trade.trade_no, "TradeAmt" => trade.amount,
        "TradeDate" => Time.current.strftime("%Y/%m/%d %H:%M:%S") }.merge(specific))
    end

    def newebpay_envelope(payload)
      gateway = PaymentSimulator.gateway("newebpay")
      merchant = PaymentProvider.find_by!(code: "newebpay").credentials_for(true)["merchant_id"]
      payload = payload.merge("Result" => payload["Result"].merge("MerchantID" => merchant))
      info = gateway.encrypt(JSON.generate(payload))
      { "Status" => payload["Status"], "MerchantID" => merchant, "Version" => "2.3", "TradeInfo" => info, "TradeSha" => gateway.trade_sha(info) }
    end

    def newebpay_result(trade, status: "SUCCESS", message: "授權成功")
      newebpay_envelope("Status" => status, "Message" => message, "Result" => { "Amt" => trade.amount, "TradeNo" => trade.trade_no, "MerchantOrderNo" => trade.number,
        "PaymentType" => "CREDIT", "RespondType" => "JSON", "PayTime" => (trade.paid_at || Time.current).strftime("%Y-%m-%d%H:%M:%S"),
        "Auth" => "930637", "Card6No" => "400022", "Card4No" => "1111", "PaymentMethod" => "CREDIT" })
    end

    def newebpay_instructions(trade)
      specific = trade.method == "atm" ? { "PaymentType" => "VACC", "BankCode" => "017", "CodeNo" => "TestAccount123456" } : { "PaymentType" => "CVS", "CodeNo" => "CVS00000012345" }
      newebpay_envelope("Status" => "SUCCESS", "Message" => "取號成功", "Result" => { "Amt" => trade.amount, "TradeNo" => trade.trade_no, "MerchantOrderNo" => trade.number,
        "ExpireDate" => 3.days.from_now.strftime("%Y-%m-%d"), "ExpireTime" => "23:59:59" }.merge(specific))
    end
  end

  # 伺服器對伺服器的 API
  module Api
    module_function

    def call(url, body)
      uri = URI.parse(url)
      _, _, provider, *rest = uri.path.split("/")
      path = rest.join("/")
      case provider
      when "ecpay" then ecpay(path, body)
      when "newebpay" then newebpay(path, body)
      when "line_pay" then JSON.generate(line_pay(path, body, URI.decode_www_form(uri.query.to_s).to_h))
      end
    end

    def ecpay(path, fields)
      signed = Payloads.ecpay_sign(fields.except("CheckMacValue"))
      return "0|CheckMacValue Error" unless signed["CheckMacValue"] == fields["CheckMacValue"] && signed["MerchantID"] == fields["MerchantID"]

      trade = TRADES[fields["MerchantTradeNo"]]
      if path == "CreditDetail/DoAction"
        error = ecpay_action(trade, fields["Action"], fields["TotalAmount"].to_i)
        return Payloads.ecpay_action_reply(trade, error)
      end

      row = trade ? { "MerchantTradeNo" => trade.number, "TradeNo" => trade.trade_no, "TradeAmt" => trade.amount, "TradeStatus" => trade.paid? ? "1" : "0",
        "PaymentDate" => trade.paid_at&.strftime("%Y/%m/%d %H:%M:%S"), "PaymentType" => "Credit_CreditCard" } : { "MerchantTradeNo" => "", "TradeNo" => "", "TradeAmt" => "0", "TradeStatus" => "10200047" }
      Payloads.ecpay_text(row)
    end

    # 照綠界測試站實際的反應：關帳前不能退刷，關帳後不能直接放棄，退刷總額不能超過訂單金額
    def ecpay_action(trade, action, amount)
      return "error_nopay" if trade.stage == "voided"

      captured = trade.stage == "captured"
      case action
      when "C" then trade.stage = "captured"
      when "R" then captured && trade.refunded + amount <= trade.amount ? trade.refunded += amount : (return "error_amount_R")
      when "E" then captured ? trade.stage = "authorized" : (return "error_cancleclose")
      when "N" then captured ? (return "error_closed") : trade.stage = "voided"
      end
      nil
    end

    def newebpay(path, fields)
      gateway = PaymentSimulator.gateway("newebpay")
      credentials = PaymentProvider.find_by!(code: "newebpay").credentials_for(true)
      if path == "API/QueryTradeInfo"
        signed = "Amt=#{fields["Amt"]}&MerchantID=#{credentials["merchant_id"]}&MerchantOrderNo=#{fields["MerchantOrderNo"]}"
        expected = OpenSSL::Digest::SHA256.hexdigest("IV=#{credentials["hash_iv"]}&#{signed}&Key=#{credentials["hash_key"]}").upcase
        return JSON.generate("Status" => "TRA10054", "Message" => "檢查碼錯誤", "Result" => []) unless expected == fields["CheckValue"]

        trade = TRADES[fields["MerchantOrderNo"]]
        return JSON.generate("Status" => "TRA10021", "Message" => "查無此筆交易", "Result" => []) unless trade

        row = { "MerchantID" => credentials["merchant_id"], "Amt" => trade.amount, "TradeNo" => trade.trade_no, "MerchantOrderNo" => trade.number,
          "TradeStatus" => trade.paid? ? "1" : "0", "PaymentType" => "CREDIT", "PayTime" => trade.paid_at&.strftime("%Y-%m-%d %H:%M:%S").to_s, "CloseStatus" => "0" }
        signed = %w[Amt MerchantID MerchantOrderNo TradeNo].map { |key| "#{key}=#{row[key]}" }.join("&")
        row["CheckCode"] = OpenSSL::Digest::SHA256.hexdigest("HashIV=#{credentials["hash_iv"]}&#{signed}&HashKey=#{credentials["hash_key"]}").upcase
        return JSON.generate("Status" => "SUCCESS", "Message" => "查詢成功", "Result" => row)
      end

      data = URI.decode_www_form(gateway.decrypt(fields["PostData_"])).to_h
      TRADES[data["MerchantOrderNo"]].refunded += data["Amt"].to_i
      JSON.generate("Status" => "SUCCESS", "Message" => "成功", "Result" => {})
    end

    def line_pay(path, body, query)
      if path == "v4/payments/request"
        trade = PaymentSimulator.open(provider: "line_pay", number: body["orderId"], amount: body["amount"], method: "line_pay",
          urls: { return: body.dig("redirectUrls", "confirmUrl"), cancel: body.dig("redirectUrls", "cancelUrl") })
        return { returnCode: "0000", info: { transactionId: trade.trade_no.to_i, paymentUrl: { web: "/__simulator/line_pay/page/#{trade.number}" } } }.deep_stringify_keys
      end

      number = path[/\d{12,}/] || query["transactionId"]
      trade = TRADES.values.find { |candidate| candidate.trade_no == number }
      code = "1150"
      info = nil
      if trade
        case path
        when /confirm\z/
          code = trade.paid? ? "1172" : (trade.status == "authorized" ? "0000" : "1101")
          PaymentSimulator.pay(trade) if code == "0000"
          info = line_pay_row(trade)
        when /check\z/ then code = { "created" => "0000", "authorized" => "0110", "cancelled" => "0121", "paid" => "0123" }.fetch(trade.status)
        when /refund\z/
          code = "0000"
          trade.refunded += body["refundAmount"].to_i
          info = { "refundTransactionId" => trade.trade_no.to_i + 1 }
        else
          code = trade.paid? ? "0000" : "1150"
          info = [ line_pay_row(trade).merge("payStatus" => "CAPTURE") ]
        end
      end
      { "returnCode" => code, "returnMessage" => "simulated", "info" => info }
    end

    def line_pay_row(trade)
      { "transactionId" => trade.trade_no.to_i, "orderId" => trade.number, "transactionDate" => (trade.paid_at || Time.current).utc.iso8601,
        "payInfo" => [ { "method" => "CREDIT_CARD", "amount" => trade.amount, "maskedCreditCardNumber" => "************1234" } ], "packages" => [ { "id" => "1", "amount" => trade.amount } ] }
    end
  end

  # 瀏覽器會看到的模擬付款頁
  class App
    def self.call(env) = new(Rack::Request.new(env)).call

    def initialize(request) = @request = request

    def call
      case @request.path_info
      when "/ecpay/Cashier/AioCheckOut/V5" then open_ecpay
      when "/newebpay/MPG/mpg_gateway" then open_newebpay
      when %r{\A/line_pay/page/(\w+)\z} then page(PaymentSimulator.find(Regexp.last_match(1)))
      when "/act" then act(PaymentSimulator.find(@request.params["number"]), @request.params["act"])
      else [ 404, { "content-type" => "text/plain" }, [ "not found" ] ]
      end
    end

    private
      def open_ecpay
        fields = @request.POST
        expected = Payloads.ecpay_sign(fields.except("CheckMacValue"))["CheckMacValue"]
        return html("檢查碼錯誤", "CheckMacValue 不符") unless expected == fields["CheckMacValue"]

        method = Gateways::Ecpay::CHOOSE.invert.merge("Credit" => "credit").fetch(fields["ChoosePayment"])
        page PaymentSimulator.open(provider: "ecpay", number: fields["MerchantTradeNo"], amount: fields["TotalAmount"].to_i, method:, urls: {
          notify: fields["ReturnURL"], return: fields["OrderResultURL"], instructions: fields["PaymentInfoURL"],
          instructions_return: fields["ClientRedirectURL"], back: fields["ClientBackURL"]
        })
      end

      def open_newebpay
        gateway = PaymentSimulator.gateway("newebpay")
        return html("檢查碼錯誤", "TradeSha 不符") unless gateway.trade_sha(@request.POST["TradeInfo"]) == @request.POST["TradeSha"]

        fields = URI.decode_www_form(gateway.decrypt(@request.POST["TradeInfo"])).to_h
        method = Gateways::Newebpay::FLAGS.find { |_, flags| flags.all? { |key, value| fields[key] == value } }.first
        page PaymentSimulator.open(provider: "newebpay", number: fields["MerchantOrderNo"], amount: fields["Amt"].to_i, method:, urls: {
          notify: fields["NotifyURL"], return: fields["ReturnURL"], instructions_return: fields["CustomerURL"], back: fields["ClientBackURL"]
        })
      end

      def act(trade, action)
        case action
        when "pay", "pay_silently"
          PaymentSimulator.pay(trade)
          notify(trade, :notify, result(trade)) if action == "pay"
          trade.offline? ? html("已模擬繳費", link(trade.urls[:back], "回到商店")) : hand_back(trade, :return, result(trade))
        when "fail"
          failure = trade.provider == "ecpay" ? Payloads.ecpay_result(trade, code: "10100058", message: "Pay Fail") : Payloads.newebpay_result(trade, status: "MPG03009", message: "交易失敗")
          hand_back(trade, :return, failure)
        when "issue"
          fields = trade.provider == "ecpay" ? Payloads.ecpay_instructions(trade) : Payloads.newebpay_instructions(trade)
          notify(trade, :instructions, fields) if trade.urls[:instructions]
          hand_back(trade, :instructions_return, fields)
        when "authorize"
          trade.status = "authorized"
          redirect("#{trade.urls[:return]}?transactionId=#{trade.trade_no}&orderId=#{trade.number}")
        when "authorize_only"
          trade.status = "authorized"
          html("已授權，但沒有回到商店", "對帳工作會在幾分鐘內補上")
        when "cancel"
          trade.status = "cancelled"
          redirect("#{trade.urls[:cancel]}?transactionId=#{trade.trade_no}&orderId=#{trade.number}")
        end
      end

      def result(trade) = trade.provider == "ecpay" ? Payloads.ecpay_result(trade) : Payloads.newebpay_result(trade)

      def notify(trade, target, fields)
        response = Net::HTTP.post_form(URI.parse(trade.urls.fetch(target)), fields)
        Rails.logger.info("[simulator] #{trade.provider} #{target} → #{response.code} #{response.body.to_s.first(60)}")
      end

      def page(trade)
        actions =
          if trade.provider == "line_pay" then { "authorize" => "同意付款", "authorize_only" => "同意付款後關掉瀏覽器", "cancel" => "取消" }
          elsif trade.offline? then { "issue" => "取得繳費資訊", "pay" => "模擬顧客已繳費" }
          else { "pay" => "付款成功", "fail" => "付款失敗", "pay_silently" => "付款成功但漏送通知" }
          end
        buttons = actions.map { |action, label| form("/__simulator/act", { number: trade.number, act: action }, label) }.join
        html("模擬#{Gateways.for(trade.provider).label}", "<p>訂單 #{h trade.number}，金額 #{trade.amount} 元，#{h trade.method}</p>#{buttons}")
      end

      def hand_back(trade, target, fields) = html("模擬完成", form(trade.urls.fetch(target), fields, "返回商店"))
      def redirect(url) = [ 303, { "location" => url }, [] ]
      def link(url, label) = %(<p><a href="#{h url}">#{h label}</a></p>)

      def form(action, fields, label)
        inputs = fields.map { |name, value| %(<input type="hidden" name="#{h name}" value="#{h value}">) }.join
        %(<form method="post" action="#{h action}">#{inputs}<p><button>#{h label}</button></p></form>)
      end

      def html(title, body)
        [ 200, { "content-type" => "text/html; charset=utf-8" }, [ "<!doctype html><meta charset=utf-8><meta name=viewport content='width=device-width'><title>#{h title}</title><h1>#{h title}</h1>#{body}" ] ]
      end

      def h(value) = ERB::Util.html_escape(value.to_s)
  end
end
