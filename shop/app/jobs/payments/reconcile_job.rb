module Payments
  # 定期查詢還沒有結果的付款。刷卡類很快就查，ATM 與超商等通知為主、每 6 小時查一次。
  class ReconcileJob < ApplicationJob
    queue_as :payments
    limits_concurrency to: 1, key: "reconcile-payments", duration: 10.minutes if respond_to?(:limits_concurrency)

    # 綠界對過於頻繁的呼叫會封鎖 30 分鐘，所以每次只查一批並拉開間隔
    BATCH = 60
    PAUSE = 0.4
    # 連續幾次問不到答案，這一輪就先放過這一家：對方故障或已經被封鎖，繼續打只會更久
    GIVE_UP_AFTER = 3

    def perform
      unanswered = Hash.new(0)
      due_payments.each do |payment|
        next if unanswered[payment.provider] >= GIVE_UP_AFTER

        unanswered[payment.provider] = Reconcile.call(payment) ? 0 : unanswered[payment.provider] + 1
        sleep PAUSE unless Rails.env.test?
      rescue => error
        Rails.error.report(error, context: { payment_id: payment.id })
      end
    end

    private
      def due_payments
        scope = Payment.unsettled.where.not(provider: %w[manual bank_transfer]).joins(:order).where(orders: { cancelled_at: nil })
        instant = scope.where(status: "pending", created_at: 2.days.ago..4.minutes.ago)
          .where("payments.last_queried_at IS NULL OR payments.last_queried_at < ?", 9.minutes.ago)
        offline = scope.where(status: "awaiting").where("payments.last_queried_at IS NULL OR payments.last_queried_at < ?", 6.hours.ago)
          .where(created_at: ..1.hour.ago)
        (instant.order(:created_at).limit(BATCH) + offline.order(:created_at).limit(BATCH)).first(BATCH)
      end
  end
end
