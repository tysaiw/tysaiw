module Payments
  # 金流串接的體檢。把「為什麼收不到付款通知」這類問題拆成可以逐項確認的事
  class Health
    Item = Data.define(:title, :state, :hint)

    def initialize(provider, base_url:)
      @provider = provider
      @base_url = base_url
    end

    def items = @items ||= [ keys, address, purchase, notification, signatures ].compact

    private
      def mode = @provider.test_mode? ? "test" : "live"
      def events = PaymentEvent.where(provider: @provider.code)

      def keys
        result = @provider.check_result(test_mode: @provider.test_mode?)
        return Item.new(title: "還沒測試連線", state: :wait, hint: "填好金鑰後按「儲存並測試連線」") unless result

        Item.new(title: result["ok"] ? "金鑰正確" : "金鑰或連線有問題", state: result["ok"] ? :ok : :bad, hint: result["message"])
      end

      def address
        uri = URI.parse(@base_url)
        return Item.new(title: "網址可以收到通知", state: :ok, hint: @base_url) if uri.scheme == "https" && uri.port == 443 && !private_host?(uri.host)

        hint = private_host?(uri.host) ? "這是你電腦上的網址，金流公司連不進來。付款結果會靠顧客導回與主動查詢更新，正式上線後才會有即時通知" : "金流公司只會通知 https 與標準埠號的網址"
        Item.new(title: "網址還不能收通知", state: :wait, hint:)
      end

      def purchase
        paid = Payment.where(provider: @provider.code, test_mode: @provider.test_mode?, status: "paid").order(:paid_at).last
        return Item.new(title: "有成功的付款", state: :ok, hint: "最近一筆在 #{stamp(paid.paid_at)}") if paid

        Item.new(title: @provider.test_mode? ? "還沒試買過" : "還沒有正式付款", state: :wait, hint: @provider.test_mode? ? "登入後台的狀態下到前台買一件，用測試卡付款" : "建議自己先用一筆小額訂單走一次，再退款")
      end

      # LINE Pay 沒有伺服器通知
      def notification
        return if @provider.code == "line_pay"

        latest = events.where(kind: "notify", verified: true).recent.first
        return Item.new(title: "收得到付款通知", state: :ok, hint: "最近一次在 #{stamp(latest.created_at)}") if latest

        paid_without_notice = Payment.where(provider: @provider.code, test_mode: @provider.test_mode?, status: "paid").exists?
        Item.new(title: "還沒收到過付款通知", state: paid_without_notice ? :bad : :wait,
          hint: paid_without_notice ? "有付款成功，卻沒收到金流主機的通知。常見原因是 Cloudflare 或防火牆擋掉了對方的連線，請放行 /payments/ 開頭的網址" : "試買一次之後會出現")
      end

      def signatures
        count = events.where(verified: false, created_at: 7.days.ago..).count
        return if count.zero?

        Item.new(title: "7 天內有 #{count} 次簽章不符", state: :bad, hint: "金鑰剛換過的話屬正常。持續出現時，可能是金鑰貼錯，或有人在試探，這些通知都沒有被採用")
      end

      def stamp(time) = time&.in_time_zone&.strftime("%m/%d %H:%M")

      def private_host?(host)
        host.nil? || host == "localhost" || host.end_with?(".local", ".localhost", ".test") || IPAddr.new(host).then { |ip| ip.private? || ip.loopback? }
      rescue IPAddr::Error
        false
      end
  end
end
