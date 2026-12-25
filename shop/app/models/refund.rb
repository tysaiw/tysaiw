class Refund < ApplicationRecord
  STATUSES = { "pending" => "處理中", "succeeded" => "已退款", "failed" => "退款失敗", "unknown" => "結果不明，請到金流後台確認" }.freeze

  belongs_to :order
  belongs_to :payment
  belongs_to :user, optional: true

  validates :amount, numericality: { only_integer: true, greater_than: 0 }
  validates :reason, length: { maximum: 200 }

  # 結果不明的退款也要佔住額度，避免重複退
  def in_flight? = status.in?(%w[pending unknown])
  def status_label = STATUSES.fetch(status)
end
