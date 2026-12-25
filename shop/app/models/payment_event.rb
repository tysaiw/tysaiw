# 與金流往來的紀錄，排查串接問題用。敏感欄位在寫入前遮罩。
class PaymentEvent < ApplicationRecord
  KINDS = {
    "request" => "建立付款", "notify" => "付款通知", "return" => "顧客導回", "instructions" => "取號結果",
    "query" => "主動查詢", "confirm" => "確認付款", "refund" => "退款", "check" => "測試連線"
  }.freeze
  MASKED = /card6no|card4no|vaccount|account|codeno|paymentno|barcode|email|phone|name|\Aip\z|checkmacvalue|tradesha|tradeinfo|hash|secret|authorization|atmaccno|maskedcredit/i

  belongs_to :payment, optional: true

  scope :recent, -> { order(id: :desc) }

  class << self
    def record!(provider:, kind:, payload:, payment: nil, verified: nil, outcome: "", ip_address: Current.ip_address)
      create!(provider:, kind:, payment:, verified:, outcome: outcome.to_s.first(250), payload: mask(payload), ip_address:, created_at: Time.current)
    end

    def mask(value, key = nil)
      case value
      when Hash then value.first(80).to_h { |name, inner| [ name.to_s.first(60), mask(inner, name.to_s) ] }
      when Array then value.first(30).map { |inner| mask(inner, key) }
      else
        text = value.to_s.scrub("?").delete("\u0000").first(300)
        key&.match?(MASKED) && text.present? ? "••••#{text.last(2) if text.length > 6}" : text
      end
    end
  end

  def kind_label = KINDS.fetch(kind, kind)
  def readonly? = false
end
