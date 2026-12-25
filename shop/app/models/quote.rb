# 詢價後給特定顧客的報價。知道連結的人才能付款，過期或撤回後失效。
# 對外行為和購物車一致（order_lines、shipping_options、placed!），所以共用同一個結帳流程。
class Quote < ApplicationRecord
  belongs_to :inquiry, optional: true
  belongs_to :variant
  belongs_to :created_by, class_name: "User", optional: true
  has_many :orders, dependent: :nullify

  has_secure_token :token, length: 40

  validates :price, numericality: { only_integer: true, greater_than: 0, less_than: 100_000_000 }
  validates :shipping_fee, numericality: { only_integer: true, in: 0..1_000_000 }
  validates :message, length: { maximum: 500 }
  validates :expires_at, presence: true, comparison: { greater_than: -> { Time.current } }, on: :create

  delegate :product, to: :variant

  def active_order = orders.detect { |order| !order.cancelled? }
  def expired? = expires_at.past?
  def usable? = revoked_at.nil? && !expired? && active_order.nil? && variant.in_stock?

  def status_label
    return "已付款" if active_order&.paid?
    return "等待付款" if active_order
    return "已撤回" if revoked_at
    return "已過期" if expired?

    "有效"
  end

  def order_lines
    return [] unless usable?

    [ Cart::Line.new(variant:, quantity: 1, unit_price: price) ]
  end
  alias_method :lines, :order_lines

  def subtotal = price
  def shipping_options = ShippingMethod.none
  def fixed_shipping_fee = shipping_fee
  def quote = self
  def placed!(_order) = inquiry&.update!(status: "quoted")
end
