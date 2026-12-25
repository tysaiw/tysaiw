module Orders
  # 出貨。已經出貨的訂單再送一次，視為更正單號
  module Ship
    class NotAllowed < StandardError; end

    CARRIERS = [ "黑貓宅急便", "新竹物流", "宅配通", "郵局", "順豐速運", "7-ELEVEN 交貨便", "全家店到店", "專人配送", "自取" ].freeze

    module_function

    # 回傳 :shipped 或 :updated
    def call(order, carrier:, number:, notify:, user:)
      carrier = carrier.to_s.strip.first(40)
      number = number.to_s.strip.first(60)
      result = order.with_lock do
        raise NotAllowed, "訂單還沒付款，不能出貨" unless order.paid?
        raise NotAllowed, "這張訂單不能出貨" if order.cancelled? || order.payment_status == "refunded"

        first_time = order.fulfillment_status == "unfulfilled"
        order.update!(tracking_carrier: carrier.presence, tracking_number: number.presence)
        order.update!(fulfillment_status: "shipped", shipped_at: Time.current) if first_time
        order.log!("shipped", [ first_time ? "已出貨" : "更新物流", carrier.presence, number.presence ].compact.join(" "), user:)
        first_time ? :shipped : :updated
      end
      OrderMailer.with(order:).shipped.deliver_later if notify
      result
    end
  end
end
