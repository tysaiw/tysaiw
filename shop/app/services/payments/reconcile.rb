module Payments
  # 主動向金流查詢，補上漏掉的通知
  module Reconcile
    module_function

    # 回傳 true 代表有得到明確答案
    def call(payment)
      return true unless payment.status.in?(%w[pending awaiting])

      payment.update_columns(last_queried_at: Time.current)
      result = payment.gateway.query(payment)
      outcome = Apply.call(payment, result)
      # 還沒付款是常態，不留紀錄，免得把真正的事件洗掉
      PaymentEvent.record!(provider: payment.provider, kind: "query", payment:, verified: true, outcome: outcome.to_s, payload: {}) unless outcome == :pending
      true
    rescue Gateways::Rejected
      true
    rescue Gateways::Error => error
      PaymentEvent.record!(provider: payment.provider, kind: "query", payment:, outcome: error.message, payload: {})
      false
    end
  end
end
