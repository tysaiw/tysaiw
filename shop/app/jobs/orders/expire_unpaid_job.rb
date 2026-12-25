module Orders
  # 釋放逾期未付款的庫存。釋放前一定先問過金流，避免取消掉其實已經付款的訂單。
  class ExpireUnpaidJob < ApplicationJob
    queue_as :payments
    limits_concurrency to: 1, key: "expire-unpaid", duration: 10.minutes if respond_to?(:limits_concurrency)

    # 金流查不到時最多再等這麼久。之後才收到款項的話，Payments::Apply 會嘗試補回庫存
    PATIENCE = 30.minutes

    def perform
      Order.overdue.find_each do |order|
        answered = order.payments.unsettled.map { |payment| Payments::Reconcile.call(payment) }.all?
        next if order.reload.paid?
        next if !answered && order.reserved_until > PATIENCE.ago

        OrderMailer.with(order:).expired.deliver_later if Orders::Cancel.call(order, reason: "expired")
      rescue => error
        Rails.error.report(error, context: { order_id: order.id })
      end
    end
  end
end
