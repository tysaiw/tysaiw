module Gateways
  # LINE Pay Online API v4。規格：developers-pay.line.me/online-api-v4
  #
  # LINE Pay 沒有伺服器通知：顧客授權後被導回商店，商店再呼叫 confirm 才會扣款。
  # 顧客授權完就關掉瀏覽器的情況，由 Payments::ReconcileJob 查詢後補做 confirm。
  class LinePay < Base
    @code = "line_pay"
    @label = "LINE Pay"
    @credential_fields = [
      Field.new(key: "channel_id", label: "Channel ID", hint: "10 碼數字", pattern: '\d{6,15}', secret: false),
      Field.new(key: "channel_secret", label: "Channel Secret Key", hint: "32 碼", pattern: "[A-Za-z0-9]{32}")
    ].freeze
    @payment_methods = { "line_pay" => PaymentMethod.new(label: "LINE Pay") }.freeze
    @console_urls = { test: "https://developers-pay.line.me/sandbox", live: "https://pay.line.me/" }.freeze
    @public_test_credentials = nil
    @setup_steps = [
      "到 developers-pay.line.me/sandbox 用 Email 申請沙箱帳號，幾分鐘內會收到登入資訊。",
      "登入商家後台，在「管理付款連結／管理連結金鑰」取得 Channel ID 與 Channel Secret Key。",
      "填進「測試金鑰」後按「儲存並測試連線」。如果出現權限錯誤，請確認沒有開啟 IP 限制，或把這台主機的 IP 加進去。",
      "登入後台的狀態下到前台用 LINE Pay 買一件。沙箱會顯示模擬付款頁，不會真的扣款。",
      "正式商店審核通過後，把正式的 Channel 資料填進「正式金鑰」，最後一步選「正式收款」。"
    ].freeze

    HOSTS = { true => "https://sandbox-api-pay.line.me", false => "https://api-pay.line.me" }.freeze
    RETRYABLE = %w[1145 1179 1198 1199 9000].freeze
    MESSAGES = {
      "1101" => "這個 LINE 帳號還沒註冊 LINE Pay",
      "1102" => "這個帳號目前無法使用 LINE Pay",
      "1104" => "找不到這個商店，請確認 Channel ID 與測試模式",
      "1105" => "這個商店目前無法使用 LINE Pay，請聯絡 LINE Pay",
      "1106" => "簽章錯誤，請確認 Channel ID 與 Channel Secret Key 是同一組",
      "1110" => "選擇的信用卡無法使用",
      "1124" => "金額資訊錯誤",
      "1141" => "付款帳戶狀態異常",
      "1142" => "餘額不足",
      "1150" => "查無交易紀錄",
      "1163" => "已超過可退款期限",
      "1164" => "超過可退款金額",
      "1165" => "這筆交易已經退款",
      "1172" => "訂單編號重複，請重新付款",
      "1180" => "付款時間已過，請重新付款",
      "1183" => "金額低於 LINE Pay 的下限",
      "1184" => "金額超過 LINE Pay 的上限",
      "2042" => "商店的退款準備金不足"
    }.freeze

    def start(payment, urls)
      name = "訂單 #{payment.order.number}"
      response = post("/v4/payments/request", {
        amount: payment.amount, currency: "TWD", orderId: payment.merchant_trade_no,
        packages: [ { id: "1", amount: payment.amount, name: store_name.first(100), products: [ { name:, quantity: 1, price: payment.amount } ] } ],
        redirectUrls: { confirmUrl: urls.fetch(:return), cancelUrl: urls.fetch(:cancel) },
        options: { payment: { capture: true }, display: { locale: "zh_TW" } }
      }, read_timeout: 15)
      ensure_success!(response)

      info = response.fetch("info")
      url = info.dig("paymentUrl", "web").to_s
      raise Rejected, "LINE Pay 回傳了非預期的付款網址" unless trusted_payment_url?(url)

      # 導回時要用這個編號核對，所以現在就存起來
      payment.update!(provider_trade_no: info.fetch("transactionId").to_s)
      Redirect.link(url)
    end

    # 扣款。金額與交易編號都用自己存的，不採用網址帶回來的值
    def confirm(payment)
      response = post("/v4/payments/#{payment.provider_trade_no}/confirm", { amount: payment.amount, currency: "TWD" }, read_timeout: 40)
      code = response["returnCode"].to_s
      return details(payment) || pending(payment) if code.in?(%w[1172 1152 1198]) || RETRYABLE.include?(code)
      return failed(payment, code, response["returnMessage"]) unless code == "0000"

      paid(payment, response.fetch("info", {}))
    rescue OutcomeUnknown
      # 逾時不代表沒扣到款，查得到交易就算數，查不到留給對帳工作
      details(payment) || pending(payment)
    end

    def query(payment)
      return pending(payment) if payment.provider_trade_no.blank?

      found = details(payment)
      return found if found

      code = get("/v4/payments/requests/#{payment.provider_trade_no}/check", "").fetch("returnCode", "").to_s
      case code
      when "0110" then confirm(payment)
      when "0121", "0122" then failed(payment, code, code == "0121" ? "顧客取消或逾時" : "付款失敗")
      else pending(payment)
      end
    end

    def refund(payment, amount)
      response = post("/v4/payments/#{payment.provider_trade_no}/refund", { refundAmount: amount })
      code = response["returnCode"].to_s
      raise OutcomeUnknown, "LINE Pay 暫時無法處理（#{code}）" if code.start_with?("190") || code.in?(%w[1198 1199 1999 9000])

      ensure_success!(response)
      RefundResult.new(reference: response.dig("info", "refundTransactionId").to_s)
    end

    def check
      response = get("/v4/payments", "orderId=CHECK#{SecureRandom.alphanumeric(12).upcase}")
      # 金鑰對了才會走到「查無交易」
      return "金鑰正確（Channel #{credential(:channel_id)}）" if response["returnCode"].to_s.in?(%w[0000 1150])

      ensure_success!(response)
    end

    def signature(path, payload, nonce)
      secret = credential(:channel_secret)
      Base64.strict_encode64(OpenSSL::HMAC.digest("SHA256", secret, "#{secret}#{path}#{payload}#{nonce}"))
    end

    private
      def host = HOSTS.fetch(test_mode)
      def trusted_payment_url?(url) = url.match?(%r{\Ahttps://(?:[a-z0-9-]+\.)+line\.me/})

      def post(path, body, read_timeout: 20)
        json = JSON.generate(body)
        parse Http.post_json("#{host}#{path}", json, headers: headers(path, json), read_timeout:)
      end

      def get(path, query)
        parse Http.get([ "#{host}#{path}", query.presence ].compact.join("?"), headers: headers(path, query).merge("Content-Type" => "application/json"))
      end

      def headers(path, payload)
        nonce = SecureRandom.uuid
        { "X-LINE-ChannelId" => credential(:channel_id), "X-LINE-Authorization-Nonce" => nonce, "X-LINE-Authorization" => signature(path, payload, nonce) }
      end

      def parse(body)
        response = JSON.parse(body)
        response["returnCode"] ||= response["resultCode"].to_s
        response["returnMessage"] ||= response["statusMessage"]
        response
      rescue JSON::ParserError
        raise OutcomeUnknown, "LINE Pay 回傳的內容無法解讀"
      end

      def ensure_success!(response)
        code = response["returnCode"].to_s
        raise Rejected.new(self.class.explain(code, response["returnMessage"]), code:) unless code == "0000"
      end

      # 已扣款的交易明細；沒有就回傳 nil
      def details(payment)
        response = get("/v4/payments", "transactionId=#{payment.provider_trade_no}")
        return unless response["returnCode"].to_s == "0000"

        row = Array.wrap(response["info"]).find { |item| item["transactionId"].to_s == payment.provider_trade_no }
        return unless row && row["orderId"].to_s == payment.merchant_trade_no && row["payStatus"].to_s.in?([ "CAPTURE", "" ])

        amount = Array.wrap(row["packages"]).sum { |package| package["amount"].to_i }
        amount = Array.wrap(row["payInfo"]).sum { |info| info["amount"].to_i } if amount.zero?
        paid(payment, row, amount:, paid_at: parse_utc(row["transactionDate"]))
      end

      def paid(payment, info, amount: payment.amount, paid_at: Time.current)
        card = Array.wrap(info["payInfo"]).filter_map { |entry| entry["maskedCreditCardNumber"].presence }.first
        Result.new(outcome: :paid, merchant_trade_no: payment.merchant_trade_no, amount:, provider_trade_no: payment.provider_trade_no,
          paid_at:, channel: Array.wrap(info["payInfo"]).map { |entry| entry["method"] }.uniq.join("+").presence, card_last4: card&.last(4))
      end

      def pending(payment) = Result.new(outcome: :pending, merchant_trade_no: payment.merchant_trade_no)

      def failed(payment, code, message)
        Result.new(outcome: :failed, merchant_trade_no: payment.merchant_trade_no, failure_code: code, failure_message: self.class.explain(code, message))
      end

      def parse_utc(value) = value.present? ? Time.iso8601(value) : Time.current
  end
end
