module Analytics
  # 付款成功後，從伺服器把購買回傳給 Meta 與 GA4。
  # ATM、超商與匯款是客人離開網站之後才付的，瀏覽器送不出購買事件，只能靠這裡補。
  class PurchaseEventJob < ApplicationJob
    retry_on Error, wait: :polynomially_longer, attempts: 6 do |job, error|
      Integration.for(job.arguments.second).remember("last_purchase" => { "ok" => false, "message" => error.message, "at" => Time.current.iso8601 }) if job.arguments.second
    end

    def perform(order_id, code = nil)
      order = Order.find(order_id)
      return if order.test? || !order.paid?
      # 兩個平台分開執行，其中一個重試時不會害另一個重送
      return %w[google meta].each { |name| self.class.perform_later(order_id, name) } if code.nil?

      code == "meta" ? to_meta(order) : to_ga4(order)
    end

    private
      def to_meta(order)
        integration = Integration.for("meta")
        pixel = StoreSetting.current.meta_pixel_id
        return unless integration.connected? && integration.config["send_purchases"] && pixel.present?

        event = Purchase.new(order).for_meta(site_url:)
        deliver(integration, order) { Meta::Client.new(integration.credentials["access_token"]).send_events(pixel, [ event ], test_event_code: integration.config["test_event_code"]) }
      end

      def to_ga4(order)
        integration = Integration.for("google")
        secret = integration.credentials["measurement_secret"]
        measurement_id = StoreSetting.current.ga4_measurement_id
        # 線上刷卡的客人會回到訂單頁，由瀏覽器送，這裡不重複送
        return unless secret.present? && measurement_id.present? && order.payments.any? { |payment| payment.paid? && !payment.online? }

        payload = Purchase.new(order).for_ga4 or return
        url = "https://www.google-analytics.com/mp/collect?#{{ measurement_id:, api_secret: secret }.to_query}"
        deliver(integration, order) { Http.post_json(url, payload) }
      end

      # 暫時性的錯誤往上丟，由 retry_on 重試；設定錯誤重試也不會好，直接記下來給後台看
      def deliver(integration, order)
        yield
        integration.remember("last_purchase" => { "ok" => true, "number" => order.number, "at" => Time.current.iso8601 })
      rescue Error => error
        raise if error.temporary?

        integration.remember("last_purchase" => { "ok" => false, "number" => order.number, "message" => error.message, "at" => Time.current.iso8601 })
      end

      def site_url = Rails.application.routes.url_helpers.root_url(**Rails.application.config.action_mailer.default_url_options)
  end
end
