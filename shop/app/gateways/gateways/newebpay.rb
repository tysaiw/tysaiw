module Gateways
  # 藍新金流 MPG 幕前支付。規格：線上交易─幕前支付技術串接手冊 NDNF-1.2.6
  class Newebpay < Base
    @code = "newebpay"
    @label = "藍新 NewebPay"
    @credential_fields = [
      Field.new(key: "merchant_id", label: "商店代號 MerchantID", hint: "MS 開頭", pattern: "[A-Za-z0-9]{6,15}", secret: false),
      Field.new(key: "hash_key", label: "HashKey", hint: "32 碼", pattern: "[A-Za-z0-9]{32}"),
      Field.new(key: "hash_iv", label: "HashIV", hint: "16 碼", pattern: "[A-Za-z0-9]{16}")
    ].freeze
    @payment_methods = {
      "credit" => PaymentMethod.new(label: "信用卡"),
      "apple_pay" => PaymentMethod.new(label: "Apple Pay"),
      "google_pay" => PaymentMethod.new(label: "Google Pay"),
      "installment" => PaymentMethod.new(label: "信用卡分期（3、6、12 期）", min: 1000),
      "atm" => PaymentMethod.new(label: "ATM 轉帳", offline: true, max: 49_999),
      "cvs" => PaymentMethod.new(label: "超商代碼繳費", offline: true, min: 30, max: 20_000),
      "barcode" => PaymentMethod.new(label: "超商條碼繳費", offline: true, slow: true, min: 20, max: 40_000)
    }.freeze
    @console_urls = { test: "https://cwww.newebpay.com/", live: "https://www.newebpay.com/" }.freeze
    @public_test_credentials = nil
    @setup_steps = [
      "到藍新測試站 cwww.newebpay.com 註冊並建立一間測試商店（跟正式站是分開的帳號）。",
      "在「會員中心／商店管理／商店資料設定」啟用要用的付款方式，並從「詳細資料」複製商店代號、HashKey、HashIV。",
      "填進「測試金鑰」後按「儲存並測試連線」。",
      "登入後台的狀態下到前台買一件，測試卡號 4000-2211-1111-1111，有效期限與末三碼任意填。",
      "到正式站 www.newebpay.com 申請並通過審核後，把正式的三組資料填進「正式金鑰」，最後一步選「正式收款」。"
    ].freeze

    HOSTS = { true => "https://ccore.newebpay.com", false => "https://core.newebpay.com" }.freeze
    MPG_VERSION = "2.3"
    FLAGS = { "credit" => { "CREDIT" => "1" }, "apple_pay" => { "APPLEPAY" => "1" }, "google_pay" => { "ANDROIDPAY" => "1" },
      "installment" => { "InstFlag" => "3,6,12" }, "atm" => { "VACC" => "1" }, "cvs" => { "CVS" => "1" }, "barcode" => { "BARCODE" => "1" } }.freeze
    MESSAGES = {
      "MPG01002" => "時間戳記錯誤，請確認主機時間",
      "MPG01009" => "商店代號錯誤",
      "MPG01012" => "訂單編號格式錯誤",
      "MPG01015" => "金額錯誤",
      "MPG02001" => "檢查碼錯誤，請確認 HashKey 與 HashIV",
      "MPG02002" => "商店還沒啟用金流服務",
      "MPG02003" => "商店還沒啟用這種付款方式，請到藍新後台開通",
      "MPG03004" => "商店已被暫停，請聯絡藍新",
      "MPG03008" => "訂單編號重複，請重新付款",
      "MPG03009" => "交易未成功，請確認卡片資料或換一張卡",
      "TRA10001" => "找不到這間商店，請確認商店代號與測試模式",
      "TRA10008" => "資料解密失敗，請確認 HashKey 與 HashIV",
      "TRA10021" => "查無此筆交易",
      "TRA10054" => "檢查碼錯誤，請確認 HashKey 與 HashIV"
    }.freeze

    def start(payment, urls)
      method = payment.payment_method
      info = {
        "MerchantID" => credential(:merchant_id), "RespondType" => "JSON", "TimeStamp" => Time.current.to_i.to_s, "Version" => MPG_VERSION,
        "LangType" => "zh-tw", "MerchantOrderNo" => payment.merchant_trade_no, "Amt" => payment.amount.to_s,
        "ItemDesc" => "訂單 #{payment.order.number}", "Email" => payment.order.email, "EmailModify" => "0", "LoginType" => "0",
        "NotifyURL" => urls.fetch(:notify), "ReturnURL" => urls.fetch(:return), "ClientBackURL" => urls.fetch(:back)
      }.merge(FLAGS.fetch(method))
      if self.class.offline?(method)
        info["ExpireDate"] = payment.pay_before.in_time_zone(taipei).strftime("%Y%m%d")
        info["CustomerURL"] = urls.fetch(:instructions_return)
      else
        info["TradeLimit"] = "900"
      end

      encrypted = encrypt(URI.encode_www_form(info))
      Redirect.form("#{host}/MPG/mpg_gateway",
        "MerchantID" => credential(:merchant_id), "TradeInfo" => encrypted, "TradeSha" => trade_sha(encrypted), "Version" => MPG_VERSION)
    end

    def parse_notification(params)
      payload = open_envelope(params)
      row = payload["Result"].is_a?(Hash) ? payload["Result"] : payload
      status = payload["Status"].to_s
      paid = status == "SUCCESS" && row["PayTime"].present?
      Result.new(
        outcome: paid ? :paid : (status == "SUCCESS" ? :pending : :failed),
        merchant_trade_no: row["MerchantOrderNo"], amount: row["Amt"].to_i, provider_trade_no: row["TradeNo"].presence,
        paid_at: parse_time(row["PayTime"].to_s.sub(/(\d{4}-\d{2}-\d{2})(\d{2}:)/, '\1 \2')), channel: row["PaymentMethod"].presence || row["PaymentType"].presence,
        card_last4: row["Card4No"].presence, auth_code: row["Auth"].presence,
        failure_code: (status unless status == "SUCCESS"), failure_message: (self.class.explain(status, payload["Message"]) unless status == "SUCCESS")
      )
    end

    # ATM、超商取號完成後由顧客的瀏覽器帶回
    def parse_instructions(params)
      payload = open_envelope(params)
      row = payload["Result"].is_a?(Hash) ? payload["Result"] : payload
      issued = payload["Status"].to_s == "SUCCESS"
      barcodes = row.values_at("Barcode_1", "Barcode_2", "Barcode_3").compact_blank
      code = row["CodeNo"].presence
      Result.new(
        outcome: issued ? :awaiting : :failed, merchant_trade_no: row["MerchantOrderNo"], amount: row["Amt"].to_i,
        provider_trade_no: row["TradeNo"].presence, channel: row["PaymentType"].presence, bank_code: row["BankCode"].presence,
        virtual_account: (code if row["PaymentType"] == "VACC"), store_code: (barcodes.join(" ").presence || (code unless row["PaymentType"] == "VACC")),
        pay_before: parse_time("#{row["ExpireDate"]} #{row["ExpireTime"]}"),
        failure_code: (payload["Status"] unless issued), failure_message: (self.class.explain(payload["Status"], payload["Message"]) unless issued)
      )
    end

    def query(payment)
      row = query_trade(payment.merchant_trade_no, payment.amount)
      outcome = { "1" => :paid, "6" => :paid, "0" => :pending, "2" => :failed, "3" => :failed }.fetch(row["TradeStatus"].to_s, :pending)
      Result.new(outcome:, merchant_trade_no: row["MerchantOrderNo"], amount: row["Amt"].to_i, provider_trade_no: row["TradeNo"].presence,
        paid_at: parse_time(row["PayTime"]), channel: row["PaymentType"].presence, card_last4: row["Card4No"].presence, auth_code: row["Auth"].presence,
        failure_code: (row["RespondCode"].presence || "failed" if outcome == :failed), failure_message: ("交易未成功" if outcome == :failed))
    end

    # 未請款：取消授權；等待請款：先取消請款再取消授權；已請款：退款
    def refund(payment, amount)
      unless payment.payment_method.in?(%w[credit installment apple_pay google_pay])
        raise Rejected.new("這種付款方式不支援線上退款，請匯款給顧客後登記人工退款", code: "manual")
      end

      whole = amount == payment.amount && payment.refunded_amount.zero?
      raise Rejected, "分期交易只能全額退款" if payment.payment_method == "installment" && !whole

      row = query_trade(payment.merchant_trade_no, payment.amount)
      case row["CloseStatus"].to_s
      when "0", "1"
        raise Rejected, "銀行還沒完成請款，目前只能全額取消。部分退款請在請款完成後（通常隔天）再試" unless whole

        close!(payment, payment.amount, close_type: "1", cancel: true) if row["CloseStatus"].to_s == "1"
        cancel_authorization!(payment)
        RefundResult.new(reference: row["TradeNo"], note: "取消授權")
      when "3"
        close!(payment, amount, close_type: "2")
        RefundResult.new(reference: row["TradeNo"], note: "已送出退款")
      else
        raise Rejected, "銀行正在處理請款，請明天再試"
      end
    end

    def check
      query_trade("CHECK#{SecureRandom.alphanumeric(12).upcase}", 100)
      "金鑰正確"
    rescue Rejected => error
      # 金鑰對了才會走到「查無交易」
      raise unless error.code == "TRA10021"

      "金鑰正確（商店 #{credential(:merchant_id)}）"
    end

    def encrypt(plain)
      cipher = OpenSSL::Cipher.new("aes-256-cbc").encrypt
      cipher.key = credential(:hash_key)
      cipher.iv = credential(:hash_iv)
      (cipher.update(plain) + cipher.final).unpack1("H*")
    end

    # 藍新回傳的密文以 32 bytes 為單位補齊，補齊長度可能是 1 到 32，
    # 標準 PKCS#7 解密只接受 1 到 16，會把合法通知當成錯誤，所以要自己拆
    def decrypt(hex)
      raise InvalidSignature, "密文格式錯誤" unless hex.to_s.match?(/\A(?:[0-9a-fA-F]{32})+\z/)

      cipher = OpenSSL::Cipher.new("aes-256-cbc").decrypt
      cipher.padding = 0
      cipher.key = credential(:hash_key)
      cipher.iv = credential(:hash_iv)
      plain = cipher.update([ hex ].pack("H*")) + cipher.final
      size = plain.getbyte(-1)
      unless size.between?(1, 32) && size <= plain.bytesize && plain.byteslice(-size, size).bytes.all?(size)
        raise InvalidSignature, "解密失敗"
      end

      plain.byteslice(0, plain.bytesize - size).force_encoding(Encoding::UTF_8).scrub("?")
    end

    def trade_sha(encrypted)
      OpenSSL::Digest::SHA256.hexdigest("HashKey=#{credential(:hash_key)}&#{encrypted}&HashIV=#{credential(:hash_iv)}").upcase
    end

    private
      def host = HOSTS.fetch(test_mode)

      def open_envelope(params)
        encrypted = params["TradeInfo"].to_s
        raise InvalidSignature, "檢查碼不符" unless secure_equal?(trade_sha(encrypted), params["TradeSha"].to_s.upcase)
        raise InvalidSignature, "商店代號不符" if params["MerchantID"].present? && params["MerchantID"] != credential(:merchant_id)

        plain = decrypt(encrypted)
        payload = plain.start_with?("{") ? JSON.parse(plain) : URI.decode_www_form(plain).to_h
        row = payload["Result"].is_a?(Hash) ? payload["Result"] : payload
        raise InvalidSignature, "商店代號不符" unless row["MerchantID"].to_s == credential(:merchant_id)

        payload
      rescue JSON::ParserError, ArgumentError
        raise InvalidSignature, "內容無法解讀"
      end

      def query_trade(merchant_trade_no, amount)
        signed = "Amt=#{amount}&MerchantID=#{credential(:merchant_id)}&MerchantOrderNo=#{merchant_trade_no}"
        check_value = OpenSSL::Digest::SHA256.hexdigest("IV=#{credential(:hash_iv)}&#{signed}&Key=#{credential(:hash_key)}").upcase
        fields = {
          "MerchantID" => credential(:merchant_id), "Version" => "1.3", "RespondType" => "JSON", "CheckValue" => check_value,
          "TimeStamp" => Time.current.to_i.to_s, "MerchantOrderNo" => merchant_trade_no, "Amt" => amount.to_s
        }
        response = parse_json(Http.post_form("#{host}/API/QueryTradeInfo", fields))
        reject!(response) unless response["Status"] == "SUCCESS"

        row = response["Result"]
        row = row.first if row.is_a?(Array)
        verify_check_code!(row)
        row
      end

      def verify_check_code!(row)
        signed = %w[Amt MerchantID MerchantOrderNo TradeNo].map { |key| "#{key}=#{row[key]}" }.join("&")
        expected = OpenSSL::Digest::SHA256.hexdigest("HashIV=#{credential(:hash_iv)}&#{signed}&HashKey=#{credential(:hash_key)}").upcase
        raise InvalidSignature, "查詢結果的檢查碼不符" unless secure_equal?(expected, row["CheckCode"])
      end

      def cancel_authorization!(payment)
        post_data!("/API/CreditCard/Cancel", "Version" => "1.0", "Amt" => payment.amount.to_s, "MerchantOrderNo" => payment.merchant_trade_no,
          "IndexType" => "1")
      end

      def close!(payment, amount, close_type:, cancel: false)
        data = { "Version" => "1.1", "Amt" => amount.to_s, "MerchantOrderNo" => payment.merchant_trade_no, "IndexType" => "1",
          "TradeNo" => payment.provider_trade_no.to_s, "CloseType" => close_type }
        data["Cancel"] = "1" if cancel
        post_data!("/API/CreditCard/Close", data)
      end

      def post_data!(path, data)
        plain = URI.encode_www_form({ "RespondType" => "JSON", "TimeStamp" => Time.current.to_i.to_s }.merge(data))
        response = parse_json(Http.post_form("#{host}#{path}", { "MerchantID_" => credential(:merchant_id), "PostData_" => encrypt(plain) }))
        reject!(response) unless response["Status"] == "SUCCESS"

        response
      end

      def reject!(response)
        code = response["Status"].to_s
        raise Rejected.new(self.class.explain(code, response["Message"]), code:)
      end

      def parse_json(body)
        JSON.parse(body)
      rescue JSON::ParserError
        raise OutcomeUnknown, "藍新回傳的內容無法解讀"
      end
  end
end
