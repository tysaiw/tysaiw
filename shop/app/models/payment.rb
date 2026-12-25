# 一次付款嘗試。同一張訂單可以有多次，例如刷卡失敗後改用 ATM。
class Payment < ApplicationRecord
  STATUSES = { "pending" => "等待付款", "awaiting" => "已取號，待繳費", "paid" => "已付款", "failed" => "付款失敗", "expired" => "已失效" }.freeze

  belongs_to :order, inverse_of: :payments
  has_many :payment_events, dependent: :nullify
  has_many :refunds, dependent: :restrict_with_error

  encrypts :virtual_account, :store_code

  validates :provider, inclusion: { in: ->(_) { Gateways.codes + %w[manual] } }
  validates :merchant_trade_no, presence: true, uniqueness: { scope: :provider }

  scope :unsettled, -> { where(status: %w[pending awaiting]) }

  def paid? = status == "paid"
  def refundable_amount = paid? ? amount - refunded_amount - refunds.select(&:in_flight?).sum(&:amount) : 0
  # 匯款沒有「取號」這一步，等的是顧客自己去轉帳
  def status_label = provider == "bank_transfer" && status == "awaiting" ? "等待匯款" : STATUSES.fetch(status)

  def provider_label = provider == "manual" ? "人工登記" : Gateways.for(provider).label
  def method_label = provider == "manual" ? "匯款／其他" : Gateways.for(provider).method_label(payment_method)
  def offline? = provider != "manual" && Gateways.for(provider).offline?(payment_method)
  def slow? = provider != "manual" && Gateways.for(provider).slow?(payment_method)
  def full_label(separator = " ") = [ provider_label, method_label ].uniq.join(separator)
  # 刷卡這類當場付完、顧客會回到網站的付款
  def online? = provider != "manual" && !offline?
  # ATM、超商與匯款收的款退不回去，只能另外匯給顧客再登記
  def refundable_online? = online?
  def gateway = PaymentProvider.find_by!(code: provider).gateway(test_mode: test_mode)
  def instructions? = virtual_account.present? || store_code.present?
end
