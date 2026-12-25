module Gateways
  # 綠界全方位金流（AIO）。規格：developers.ecpay.com.tw
  class Ecpay < Base
    @code = "ecpay"
    @label = "綠界 ECPay"
    @credential_fields = [
      Field.new(key: "merchant_id", label: "特店編號 MerchantID", hint: "7 碼數字", pattern: '\d{7,10}', secret: false),
      Field.new(key: "hash_key", label: "HashKey", hint: "16 碼", pattern: "[A-Za-z0-9]{16}"),
      Field.new(key: "hash_iv", label: "HashIV", hint: "16 碼", pattern: "[A-Za-z0-9]{16}")
    ].freeze
    @payment_methods = {
      "credit" => PaymentMethod.new(label: "信用卡"),
      "apple_pay" => PaymentMethod.new(label: "Apple Pay"),
      "installment" => PaymentMethod.new(label: "信用卡分期（3、6、12 期）", min: 1000),
      "atm" => PaymentMethod.new(label: "ATM 轉帳", offline: true, min: 15, max: 49_999),
      "cvs" => PaymentMethod.new(label: "超商代碼繳費", offline: true, min: 33, max: 20_000),
      "barcode" => PaymentMethod.new(label: "超商條碼繳費", offline: true, slow: true, min: 17, max: 40_000)
    }.freeze
    @console_urls = { test: "https://vendor-stage.ecpay.com.tw/", live: "https://vendor.ecpay.com.tw/" }.freeze
    # 綠界官方文件公布的共用測試特店，任何人都能用
    @public_test_credentials = { "merchant_id" => "3002607", "hash_key" => "pwFHCqoQZGmho4w6", "hash_iv" => "EkRm7iFT261dpevs" }.freeze
    @setup_steps = [
      "按「填入官方測試帳號並測試」就能開始，不需要申請。",
      "登入後台的狀態下到前台買一件，測試卡號 4311-9522-2222-2222，有效期限填未來的月份，安全碼任意 3 碼，簡訊驗證碼 1234。",
      "到綠界申請特店。審核通過後，在廠商後台「系統開發管理／系統介接設定」複製正式的三組資料，填進「正式金鑰」。",
      "在最後一步選「正式收款」並儲存，然後自己買一件最便宜的商品確認。"
    ].freeze

    HOSTS = { true => "https://payment-stage.ecpay.com.tw", false => "https://payment.ecpay.com.tw" }.freeze
    CHOOSE = { "credit" => "Credit", "installment" => "Credit", "apple_pay" => "ApplePay", "atm" => "ATM", "cvs" => "CVS", "barcode" => "BARCODE" }.freeze
    ISSUED_CODES = %w[2 10100073].freeze
    UNDECIDED_CODES = %w[10300066].freeze
    # 送去刷卡的顧客，在綠界的頁面上還能改用這些付款，而且沒有參數可以關掉
    WALLETS = {
      /\ADigitalPayment_jko/i => "街口支付", /\ADigitalPayment_ipass/i => "iPASS MONEY", /\ADigitalPayment/i => "電子支付",
      /\ATWQR/i => "TWQR 行動支付", /\AWeiXin/i => "微信支付", /\ABNPL/i => "無卡分期"
    }.freeze
    REFUND_ERRORS = {
      "error_amount_R" => "綠界那邊能退的金額不夠，可能已經在綠界後台退過。請先到廠商後台查這筆交易",
      "error_nopay" => "綠界那邊沒有可以退的款項，可能已經在綠界後台退過或取消授權。請先到廠商後台查這筆交易",
      "error_closed" => "綠界正在關帳，請明天早上 6 點以後再退",
      "error_cancleclose" => "綠界正在關帳，請明天早上 6 點以後再退",
      "error_overDate" => "這筆交易超過綠界的關帳期限，要請綠界客服處理"
    }.freeze
    # 只代表這種退法不適用目前的狀態，不是真正的原因
    WRONG_STAGE = %w[error_amount_R error_nopay error_closed error_cancleclose].freeze
    MESSAGES = {
      "10100058" => "3D 驗證沒有完成，請重新刷卡並完成簡訊驗證",
      "10100248" => "發卡銀行拒絕這筆交易，請洽發卡銀行或換一張卡",
      "10100251" => "卡片已過期，請換一張卡",
      "10100252" => "額度或餘額不足，請換一張卡",
      "10100254" => "交易未成功，請洽發卡銀行確認交易限制",
      "10100255" => "這張卡已掛失，請換一張卡",
      "10100256" => "這張卡無法使用，請換一張卡",
      "10200073" => "檢查碼錯誤，請確認 HashKey 與 HashIV",
      "10200095" => "顧客沒有完成付款",
      "10200141" => "特店沒有開啟收款服務，或測試與正式的金鑰混用",
      "10300023" => "這個特店沒有任何可用的付款方式，請確認特店編號與服務是否開通",
      "10300066" => "付款結果確認中",
      "10800001" => "觸發綠界風險控管，請稍後再試或換一種付款方式",
      "5100070" => "金額超出這種付款方式的上下限",
      "5100071" => "特店尚未開通這種付款方式"
    }.freeze

    class << self
      # 官方規則：依參數名排序（不分大小寫）、前後加上 HashKey 與 HashIV、
      # 以 .NET 的方式做 URL 編碼並轉小寫，再取 SHA256 大寫
      def check_mac_value(params, hash_key, hash_iv)
        pairs = params.reject { |key, _| key.to_s == "CheckMacValue" }.sort_by { |key, _| key.to_s.downcase }
        raw = "HashKey=#{hash_key}&#{pairs.map { |key, value| "#{key}=#{value}" }.join("&")}&HashIV=#{hash_iv}"
        OpenSSL::Digest::SHA256.hexdigest(dotnet_encode(raw)).upcase
      end

      def switched_to(channel) = WALLETS.find { |pattern, _| pattern.match?(channel.to_s) }&.last

      def dotnet_encode(text)
        CGI.escape(text).gsub("~", "%7e").downcase
          .gsub("%21", "!").gsub("%2a", "*").gsub("%28", "(").gsub("%29", ")").gsub("%2d", "-").gsub("%5f", "_").gsub("%2e", ".")
      end
    end

    def start(payment, urls)
      order = payment.order
      method = payment.payment_method
      fields = {
        "MerchantID" => credential(:merchant_id),
        "MerchantTradeNo" => payment.merchant_trade_no,
        "MerchantTradeDate" => Time.current.in_time_zone(taipei).strftime("%Y/%m/%d %H:%M:%S"),
        "PaymentType" => "aio",
        "TotalAmount" => payment.amount.to_s,
        "TradeDesc" => "Order #{order.number}",
        # 綠界的防火牆會擋掉含有指令類關鍵字的品名，所以只送訂單編號，不送商品名稱
        "ItemName" => "訂單 #{order.number}",
        "ReturnURL" => urls.fetch(:notify),
        "ChoosePayment" => CHOOSE.fetch(method),
        "ClientBackURL" => urls.fetch(:back),
        "NeedExtraPaidInfo" => "Y",
        "EncryptType" => "1"
      }
      if self.class.offline?(method)
        fields["PaymentInfoURL"] = urls.fetch(:instructions)
        fields["ClientRedirectURL"] = urls.fetch(:instructions_return)
        days = [ (payment.pay_before.to_date - Time.zone.today).to_i, 1 ].max
        case method
        when "atm" then fields["ExpireDate"] = days.to_s
        when "cvs" then fields["StoreExpireDate"] = [ ((payment.pay_before - Time.current) / 60).to_i, 60 ].max.to_s
        when "barcode" then fields["StoreExpireDate"] = days.to_s
        end
      else
        fields["OrderResultURL"] = urls.fetch(:return)
        fields["UnionPay"] = "2" if method == "credit"
        fields["CreditInstallment"] = "3,6,12" if method == "installment"
      end
      Redirect.form("#{host}/Cashier/AioCheckOut/V5", sign(fields))
    end

    def parse_notification(params)
      verify!(params)
      code = params["RtnCode"].to_s
      outcome =
        if code == "1" then :paid
        elsif UNDECIDED_CODES.include?(code) then :pending
        else :failed
        end
      Result.new(
        outcome:, merchant_trade_no: params["MerchantTradeNo"], amount: params["TradeAmt"].to_i,
        provider_trade_no: params["TradeNo"], paid_at: parse_time(params["PaymentDate"]), channel: params["PaymentType"],
        card_last4: params["card4no"].presence, auth_code: params["auth_code"].presence,
        failure_code: (code if outcome == :failed), failure_message: (self.class.explain(code, params["RtnMsg"]) if outcome == :failed),
        simulated: params["SimulatePaid"].to_s == "1", data: { "gwsr" => params["gwsr"] }.compact_blank
      )
    end

    # ATM、超商取號結果
    def parse_instructions(params)
      verify!(params)
      code = params["RtnCode"].to_s
      issued = ISSUED_CODES.include?(code)
      barcodes = params.values_at("Barcode1", "Barcode2", "Barcode3").compact_blank
      Result.new(
        outcome: issued ? :awaiting : :failed, merchant_trade_no: params["MerchantTradeNo"], amount: params["TradeAmt"].to_i,
        provider_trade_no: params["TradeNo"], channel: params["PaymentType"],
        bank_code: params["BankCode"].presence, virtual_account: params["vAccount"].presence,
        store_code: params["PaymentNo"].presence || barcodes.join(" ").presence, pay_before: parse_deadline(params["ExpireDate"]),
        failure_code: (code unless issued), failure_message: (self.class.explain(code, params["RtnMsg"]) unless issued)
      )
    end

    def query(payment)
      response = query_trade(payment.merchant_trade_no)
      outcome =
        case response["TradeStatus"].to_s
        when "1" then :paid
        when "0" then :pending
        when "10200095" then :failed
        else :pending
        end
      Result.new(
        outcome:, merchant_trade_no: response["MerchantTradeNo"], amount: response["TradeAmt"].to_i, provider_trade_no: response["TradeNo"].presence,
        paid_at: parse_time(response["PaymentDate"]), channel: response["PaymentType"].presence,
        failure_code: (response["TradeStatus"] if outcome == :failed), failure_message: (self.class.explain(response["TradeStatus"]) if outcome == :failed)
      )
    end

    # 刷卡分兩段：先授權，晚上 8 點多「關帳」後綠界才向銀行請款，前後能用的退款方式不同。
    # 已關帳：退刷（R）。還沒關帳：只能整筆放棄（N），已經排進關帳的要先取消（E）再放棄。
    # 還沒關帳卻只退一部分：先關帳（C）再退刷，剩下的錢本來就要請款。
    # 沒有查詢碼就無法先問狀態，所以依序嘗試；狀態不符時綠界只會回錯誤，不會重複退。
    def refund(payment, amount)
      if payment.switched_to || !payment.payment_method.in?(%w[credit installment apple_pay])
        raise Rejected.new("這種付款方式不支援線上退款，請匯款給顧客後登記人工退款", code: "manual")
      end

      untouched = payment.refunded_amount.zero?
      whole = untouched && amount == payment.amount
      raise Rejected, "分期交易只能全額退款" if payment.payment_method == "installment" && !whole
      raise Rejected, "綠界每天 20:15 到 20:30 在關帳，這段時間不能退款，請 20:30 以後再試" if closing_accounts?

      plans = whole ? [ %w[R], %w[N], %w[E N] ] : [ %w[R], (%w[C R] if untouched) ].compact
      rejections = []
      plans.each do |actions|
        return RefundResult.new(reference: carry_out(payment, actions, amount))
      rescue Rejected => error
        raise if error.code.in?(%w[connect halfway])

        rejections << error
      end
      raise rejections.find { |error| !error.code.in?(WRONG_STAGE) } || rejections.first
    end

    def check
      response = query_trade("CHECK#{SecureRandom.alphanumeric(12).upcase}")
      "金鑰正確（特店 #{response["MerchantID"].presence || credential(:merchant_id)}）"
    end

    private
      def host = HOSTS.fetch(test_mode)
      def sign(fields) = fields.merge("CheckMacValue" => self.class.check_mac_value(fields, credential(:hash_key), credential(:hash_iv)))

      def verify!(params)
        expected = self.class.check_mac_value(params, credential(:hash_key), credential(:hash_iv))
        raise InvalidSignature, "檢查碼不符" unless secure_equal?(expected, params["CheckMacValue"].to_s.upcase)
        raise InvalidSignature, "特店編號不符" unless params["MerchantID"].to_s == credential(:merchant_id)
      end

      def query_trade(merchant_trade_no)
        fields = { "MerchantID" => credential(:merchant_id), "MerchantTradeNo" => merchant_trade_no, "TimeStamp" => Time.current.to_i.to_s }
        body = Http.post_form("#{host}/Cashier/QueryTradeInfo/V5", sign(fields))
        response = parse_body(body)
        unless response.key?("CheckMacValue") && response["TradeStatus"].present?
          raise Rejected.new(body.to_s.first(200).presence || "綠界沒有回傳內容", code: response["RtnCode"] || response["TradeStatus"])
        end
        verify!(response)
        response
      end

      # 第一步就被拒絕代表狀態不符，可以換別種退法。
      # 取消了關帳卻放棄不了授權的話，這筆錢既沒退也不會請款，要請人去看
      def carry_out(payment, actions, amount)
        actions.map do |action|
          act!(payment, action, action == "R" ? amount : payment.amount)
        rescue Rejected => error
          raise unless actions == %w[E N] && action == "N"

          raise Rejected.new("綠界已經取消關帳，但放棄授權沒有成功：#{error.message}", code: "halfway")
        end.last
      end

      def act!(payment, action, amount)
        fields = {
          "MerchantID" => credential(:merchant_id), "MerchantTradeNo" => payment.merchant_trade_no,
          "TradeNo" => payment.provider_trade_no, "Action" => action, "TotalAmount" => amount.to_s
        }
        response = parse_body(Http.post_form("#{host}/CreditDetail/DoAction", sign(fields)))
        return "#{response["TradeNo"]}-#{action}" if response["RtnCode"].to_s == "1"

        text = response["RtnMsg"].presence || response["RtnCode"] || "沒有說明"
        reason = text[/error_\w+/]
        raise Rejected.new(REFUND_ERRORS[reason] || "綠界拒絕退款：#{text}。已經關帳的交易，請先確認綠界帳戶的餘額夠退", code: reason || response["RtnCode"])
      end

      # 官方規定這段時間不要呼叫退款。測試環境不會真的關帳
      def closing_accounts?
        !test_mode && Time.current.in_time_zone(taipei).strftime("%H%M").between?("2015", "2030")
      end

      # 綠界的回應長得像網址參數，但值沒有編碼：中文、空白、加號都是原樣，不能用標準的方式解碼
      def parse_body(body)
        body.to_s.strip.split("&").to_h { |pair| pair.partition("=").values_at(0, 2) }
      end

      # ATM 只給日期，代表當天 23:59 前有效
      def parse_deadline(value)
        time = parse_time(value)
        time && !value.to_s.include?(":") ? time.end_of_day : time
      end
  end
end
