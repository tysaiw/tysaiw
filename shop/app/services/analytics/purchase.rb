module Analytics
  # 付款完成的訂單，換成 GA4 與 Meta 看得懂的購買事件。
  # 瀏覽器和伺服器送的是同一個編號，平台會去重，不會算成兩筆。
  class Purchase
    TAIWAN = "886"

    def initialize(order)
      @order = order
    end

    def event_id = "purchase-#{@order.number}"

    def items
      @items ||= @order.order_items.map do |item|
        { item_id: item.sku.presence || item.product&.slug || item.title, item_name: item.title, item_variant: item.variant_title.presence,
          price: item.unit_price, quantity: item.quantity }.compact
      end
    end

    # 顧客付完款回到訂單頁時，由瀏覽器送出
    def for_browser = { name: "purchase", event_id: }.merge(ga4_params)

    # GA4 Measurement Protocol。只有當初 GA4 有發給這位顧客編號時才送得出去
    def for_ga4
      source = @order.attribution
      return if source["ga_client_id"].blank?

      session = { session_id: source["ga_session_id"], engagement_time_msec: 1 }.compact
      { client_id: source["ga_client_id"], timestamp_micros: (paid_at.to_f * 1_000_000).to_i, events: [ { name: "purchase", params: ga4_params.merge(session) } ] }
    end

    # Meta Conversions API。Email、電話、郵遞區號依規定先正規化再做 SHA-256
    def for_meta(site_url:)
      {
        event_name: "Purchase", event_time: paid_at.to_i, event_id:, action_source: "website", event_source_url: site_url,
        user_data: {
          em: [ digest(@order.email.strip.downcase) ], ph: [ digest(international_phone) ], zp: (digest(@order.postal_code) if @order.postal_code.present?), country: digest("tw"),
          client_ip_address: @order.client_ip, client_user_agent: @order.user_agent, fbp: @order.attribution["fbp"], fbc: click_id
        }.compact,
        custom_data: {
          currency: "TWD", value: @order.total, order_id: @order.number, content_type: "product", content_ids: items.pluck(:item_id),
          contents: items.map { |item| { id: item[:item_id], quantity: item[:quantity], item_price: item[:price] } }, num_items: items.sum { |item| item[:quantity] }
        }
      }
    end

    private
      def paid_at = @order.paid_at || Time.current
      def digest(value) = OpenSSL::Digest::SHA256.hexdigest(value)
      def international_phone = "#{TAIWAN}#{@order.phone.gsub(/\D/, "").delete_prefix(TAIWAN).delete_prefix("0")}"

      def ga4_params
        { transaction_id: @order.number, currency: "TWD", value: @order.total, shipping: @order.shipping_fee, items: }
      end

      # 像素被瀏覽器擋掉時沒有 _fbc，用網址上的 fbclid 照 Meta 的格式組回來
      def click_id
        source = @order.attribution
        source["fbc"].presence || ("fb.1.#{source["at"].to_i * 1000}.#{source["fbclid"]}" if source["fbclid"].present? && source["at"].present?)
      end
  end
end
