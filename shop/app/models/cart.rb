class Cart < ApplicationRecord
  MAX_LINES = 50

  Line = Data.define(:variant, :quantity, :unit_price) do
    def total = unit_price * quantity
  end

  has_many :cart_items, -> { order(:id) }, dependent: :destroy, inverse_of: :cart

  scope :stale, -> { where(updated_at: ..60.days.ago) }

  # 回傳實際放進去的數量；庫存不夠時會少於要求的數量
  def add(variant, quantity)
    with_lock do
      item = cart_items.find_or_initialize_by(variant: variant)
      next 0 if item.new_record? && cart_items.count >= MAX_LINES

      before = item.new_record? ? 0 : item.quantity
      wanted = [ before + quantity, variant.max_quantity ].min
      next 0 unless wanted.positive?

      item.update!(quantity: wanted)
      touch
      wanted - before
    end
  end

  def set_quantity(item, quantity)
    with_lock do
      quantity.positive? ? item.update!(quantity: [ quantity, item.variant.max_quantity, 1 ].sort[1]) : item.destroy!
      touch
    end
  end

  def items_with_products
    @items_with_products ||= cart_items.includes(variant: [ :media_asset, product: { product_images: { media_asset: { file_attachment: :blob } } } ]).to_a
  end

  # 只有還在架上而且買得到的才算進金額
  def lines
    items_with_products.select(&:buyable?).map { |item| Line.new(variant: item.variant, quantity: item.quantity, unit_price: item.variant.price) }
  end

  def subtotal = lines.sum(&:total)
  def count = items_with_products.sum(&:quantity)
  def empty? = items_with_products.empty?

  def order_lines
    @items_with_products = nil
    lines
  end

  def shipping_options = ShippingMethod.for(lines)
  def fixed_shipping_fee = nil
  def quote = nil

  def placed!(_order)
    cart_items.destroy_all
    @items_with_products = nil
  end

  def reload(*)
    @items_with_products = nil
    super
  end
end
