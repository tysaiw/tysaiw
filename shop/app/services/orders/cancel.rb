module Orders
  # 取消未付款的訂單並釋放庫存。已付款的訂單要走退款。
  module Cancel
    module_function

    def call(order, reason:, user: nil)
      order.with_lock do
        next false if order.paid? || order.cancelled?

        Inventory::Ledger.release!(order)
        order.payments.unsettled.each { |payment| payment.update!(status: "expired") }
        order.update!(cancelled_at: Time.current, cancel_reason: reason, reserved_until: nil)
        order.log!("cancelled", Order::CANCEL_REASONS.fetch(reason), user:)
        true
      end
    end
  end
end
