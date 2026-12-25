class ShippingMethod < ApplicationRecord
  validates :name, presence: true, length: { maximum: 40 }
  validates :description, length: { maximum: 200 }
  validates :fee, numericality: { only_integer: true, in: 0..1_000_000 }
  validates :free_over, numericality: { only_integer: true, greater_than: 0 }, allow_nil: true

  scope :active, -> { where(active: true) }
  scope :ordered, -> { order(:position, :id) }

  # 購物車裡只要有需要專人配送的作品，就只列出能送作品的方式
  def self.for(lines)
    scope = active.ordered
    lines.any? { |line| line.variant.product.shipping_class == "art" } ? scope.where(handles_art: true) : scope
  end

  def fee_for(subtotal) = free_over.present? && subtotal >= free_over ? 0 : fee
end
