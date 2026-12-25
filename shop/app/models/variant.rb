# 可購買的最小單位。on_hand 是實體庫存，reserved 是未付款訂單保留的數量。
# 兩者只能透過 Inventory::Ledger 改動，才會留下異動紀錄。
class Variant < ApplicationRecord
  MAX_PER_ORDER = 20

  belongs_to :product, inverse_of: :variants
  belongs_to :media_asset, optional: true
  has_many :inventory_movements, dependent: :delete_all
  has_many :cart_items, dependent: :destroy
  has_many :order_items, dependent: :nullify

  attr_readonly :on_hand, :reserved

  # 商品表單填的庫存，以及打開表單當下看到的數量。兩者的差額才是要調整的量，
  # 這樣編輯期間有人下單也不會被舊數字蓋掉
  attribute :stock, :integer
  attribute :stock_seen, :integer

  normalizes :sku, with: ->(value) { value.strip.presence }
  normalizes :option1, :option2, :option3, with: ->(value) { value.strip.presence }

  validates :price, numericality: { only_integer: true, greater_than_or_equal_to: 0, less_than: 100_000_000 }
  validates :compare_at_price, numericality: { only_integer: true, greater_than_or_equal_to: 0, less_than: 100_000_000 }, allow_nil: true
  validates :stock, numericality: { only_integer: true, in: 0..1_000_000 }, allow_nil: true
  validates :low_stock_threshold, numericality: { only_integer: true, in: 0..10_000 }
  validates :sku, uniqueness: { message: "已經被其他規格使用" }, length: { maximum: 60 }, allow_nil: true
  validates :option1, :option2, :option3, length: { maximum: 60 }
  validates :width_cm, :height_cm, numericality: { greater_than: 0, less_than: 10_000 }, allow_nil: true

  before_destroy :refuse_when_reserved

  scope :tracked, -> { where(track_inventory: true) }
  scope :low_stock, -> { tracked.where("on_hand - reserved <= low_stock_threshold") }

  def available = track_inventory? ? on_hand - reserved : MAX_PER_ORDER
  def in_stock? = available.positive?
  def low_stock? = track_inventory? && available <= low_stock_threshold
  def max_quantity = [ available, MAX_PER_ORDER ].min

  def option_at(index) = public_send(:"option#{index + 1}")
  def options = product.option_names.each_index.map { |index| option_at(index) }.compact_blank
  def title = options.join(" / ")
  def full_title = [ product.title, title.presence ].compact.join("｜")

  def discounted? = compare_at_price.to_i > price
  def image = media_asset || product.cover

  private
    def refuse_when_reserved
      return if self.class.where(id: id).pick(:reserved).to_i.zero?

      errors.add(:base, "還有未付款訂單保留著這個規格，暫時不能刪除")
      throw :abort
    end
end
