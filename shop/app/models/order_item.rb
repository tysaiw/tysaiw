class OrderItem < ApplicationRecord
  belongs_to :order, inverse_of: :order_items
  belongs_to :product, optional: true
  belongs_to :variant, optional: true
  belongs_to :media_asset, optional: true

  def total = unit_price * quantity
  def full_title = [ title, variant_title.presence ].compact.join("｜")
end
