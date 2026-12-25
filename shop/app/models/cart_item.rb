class CartItem < ApplicationRecord
  belongs_to :cart, inverse_of: :cart_items
  belongs_to :variant

  validates :quantity, numericality: { only_integer: true, in: 1..Variant::MAX_PER_ORDER }

  def problem
    product = variant.product
    return "已下架" unless product.on_sale?
    return "此作品請改用詢價" if product.price_on_request?
    return "已售完" unless variant.in_stock?
    return "庫存只剩 #{variant.available} 件" if variant.available < quantity

    nil
  end

  def buyable? = problem.nil?
end
