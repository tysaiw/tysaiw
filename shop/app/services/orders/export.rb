require "csv"

module Orders
  # 訂單匯出成 CSV。開頭加 BOM，Excel 直接打開中文才不會變亂碼
  class Export
    LIMIT = 10_000
    HEADERS = %w[訂單編號 成立時間 付款時間 狀態 姓名 電話 Email 郵遞區號 地址 配送方式 物流 物流單號 商品 件數 商品小計 運費 總計 已退款 付款方式 金流交易編號 發票類型 載具 統一編號 抬頭 愛心碼 發票號碼 顧客備註 內部備註].freeze

    def initialize(scope) = @scope = scope

    def to_csv
      rows = CSV.generate do |csv|
        csv << HEADERS
        @scope.includes(:order_items, :payments).limit(LIMIT).each { |order| csv << row(order).map { |value| self.class.safe(value) } }
      end
      "\uFEFF#{rows}"
    end

    # Excel 會把 = + - @ 開頭的儲存格當成公式執行。顧客填的內容一律擋成純文字
    def self.safe(value)
      return value unless value.is_a?(String)

      value.match?(/\A[\s]*[=+\-@\t\r]/) ? "'#{value}" : value
    end

    private
      def row(order)
        payment = order.settled_payment
        [
          order.number, time(order.created_at), time(order.paid_at), order.state_label, order.customer_name, phone(order.phone), order.email, order.postal_code,
          [ order.city, order.district, order.address_line ].compact_blank.join, order.shipping_method_name, order.tracking_carrier, order.tracking_number,
          order.order_items.map { |item| "#{item.full_title} ×#{item.quantity}" }.join("；"), order.item_count, order.subtotal, order.shipping_fee, order.total, order.refunded_total,
          ("#{payment.provider_label} #{payment.method_label}" if payment), payment&.provider_trade_no, order.invoice_type_label, order.invoice_carrier, order.invoice_tax_id,
          order.invoice_title, order.invoice_love_code, order.invoice_number, order.customer_note, order.internal_note
        ]
      end

      def time(value) = value&.in_time_zone&.strftime("%Y/%m/%d %H:%M")

      # 加上連字號，Excel 才不會把開頭的 0 吃掉
      def phone(value) = value.to_s.match?(/\A09\d{8}\z/) ? value.sub(/(\d{4})(\d{3})(\d{3})/, '\1-\2-\3') : value
  end
end
