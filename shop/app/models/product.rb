class Product < ApplicationRecord
  include Sluggable

  KINDS = { "standard" => "規格商品", "original" => "原作（單件）", "print" => "複製畫" }.freeze
  STATUSES = { "draft" => "草稿", "active" => "上架", "archived" => "封存" }.freeze
  SHIPPING_CLASSES = { "standard" => "一般配送", "art" => "作品專人配送" }.freeze
  MAX_OPTIONS = 3

  belongs_to :original, class_name: "Product", optional: true
  has_many :prints, -> { where(kind: "print") }, class_name: "Product", foreign_key: :original_id, dependent: :nullify, inverse_of: :original

  has_many :variants, -> { order(:position, :id) }, dependent: :destroy, inverse_of: :product
  has_many :product_images, -> { order(:position, :id) }, dependent: :destroy, inverse_of: :product
  has_many :images, through: :product_images, source: :media_asset
  has_many :collection_products, dependent: :destroy
  has_many :collections, through: :collection_products
  has_many :order_items, dependent: :nullify
  has_many :inquiries, dependent: :nullify

  accepts_nested_attributes_for :variants, allow_destroy: true

  normalizes :title, :subtitle, :artist_name, :medium, :artwork_year, :framing, :signature_note, :seo_title, :seo_description,
    with: ->(value) { value.strip }
  normalizes :option_names, with: ->(names) { Array(names).map { |name| name.to_s.strip }.reject(&:blank?).first(MAX_OPTIONS) }

  before_validation :ensure_original_shape
  before_save { self.description = RichText.sanitize(description) }

  validates :title, presence: true, length: { maximum: 120 }
  validates :subtitle, :artist_name, :medium, :framing, :signature_note, length: { maximum: 120 }
  validates :artwork_year, length: { maximum: 30 }
  validates :seo_title, length: { maximum: 120 }
  validates :seo_description, length: { maximum: 300 }
  validates :kind, inclusion: { in: KINDS.keys }
  validates :status, inclusion: { in: STATUSES.keys }
  validates :shipping_class, inclusion: { in: SHIPPING_CLASSES.keys }
  validates :height_cm, :width_cm, :depth_cm, numericality: { greater_than: 0, less_than: 10_000 }, allow_nil: true
  validates :variants, presence: { message: "至少要有一個規格" }
  validate :original_is_single, if: :original_work?
  validate :schedule_makes_sense
  validate :option_values_present
  validate :sellable_when_active

  scope :on_sale, ->(now = Time.current) {
    where(status: "active")
      .where("products.publish_at IS NULL OR products.publish_at <= ?", now)
      .where("products.unpublish_at IS NULL OR products.unpublish_at > ?", now)
  }
  scope :newest, -> { order(Arel.sql("COALESCE(products.publish_at, products.created_at) DESC"), id: :desc) }
  scope :with_card_data, -> { includes(:variants, product_images: { media_asset: { file_attachment: :blob } }, original: { product_images: :media_asset }) }
  scope :artworks, -> { where(kind: %w[original print]) }
  scope :scheduled, ->(now = Time.current) { where(status: "active").where("products.publish_at > ?", now) }
  scope :ended, ->(now = Time.current) { where(status: "active").where("products.unpublish_at <= ?", now) }
  scope :kept, -> { where.not(status: "archived") }
  scope :search, ->(term) {
    pattern = "%#{sanitize_sql_like(term.to_s.strip)}%"
    where("products.title ILIKE :q OR products.artist_name ILIKE :q OR products.slug ILIKE :q OR EXISTS (SELECT 1 FROM variants WHERE variants.product_id = products.id AND variants.sku ILIKE :q)", q: pattern)
  }

  def original_work? = kind == "original"
  def print? = kind == "print"
  def artwork? = original_work? || print?
  def kind_label = KINDS.fetch(kind)

  def on_sale?(now = Time.current)
    status == "active" && (publish_at.nil? || publish_at <= now) && (unpublish_at.nil? || unpublish_at > now)
  end

  # 後台列表用的狀態：排程中與已到期也要看得出來
  def display_status(now = Time.current)
    return STATUSES.fetch(status) unless status == "active"
    return "排程上架" if publish_at&.>(now)
    return "已下架" if unpublish_at&.<=(now)

    STATUSES.fetch("active")
  end

  # 藝廊慣例：紅點是已售出，半紅點是保留中
  def original_state
    return unless original_work?

    variant = variants.first
    return :sold if variant.nil? || variant.on_hand.zero?
    return :held if variant.available.zero?

    :available
  end

  # 馬上上架：清掉還沒到的上架時間與已經過去的下架時間
  def put_on_sale!(now = Time.current)
    update!(status: "active", publish_at: (publish_at if publish_at && publish_at <= now) || now, unpublish_at: (unpublish_at if unpublish_at&.>(now)))
  end

  def available? = variants.any?(&:in_stock?)
  def purchasable? = on_sale? && !price_on_request? && available?

  def cover = product_images.first&.media_asset
  # 掛在展牆上的圖。複製畫的首圖常是裝框的情境照，所以優先用原作的圖
  def wall_image = (original&.cover if print?) || cover

  # 圖片比例和作品尺寸相符，才當成作品本身來掛；差太多的多半是情境照
  def flat_cover?
    return original_work? unless print? && cover && display_size

    width, height = display_size
    (cover.aspect / (width / height)).between?(0.94, 1.06)
  end
  def price_range = variants.map(&:price).minmax
  def on_discount? = variants.any?(&:discounted?)

  # 展牆與空間示意用的實際尺寸 [寬, 高]（公分）。複製畫取第一個有填尺寸的規格
  def display_size
    return [ width_cm, height_cm ].map(&:to_f) if width_cm && height_cm

    sized = variants.find { |variant| variant.width_cm && variant.height_cm }
    [ sized.width_cm, sized.height_cm ].map(&:to_f) if sized
  end

  def dimensions_label
    parts = [ height_cm, width_cm, depth_cm ].compact.map { |value| format("%g", value) }
    "#{parts.join(" × ")} cm" if parts.size >= 2
  end

  # [{ name: "尺寸", values: ["A4", "A3"] }]
  def options
    option_names.each_with_index.map do |name, index|
      { name:, values: variants.reject(&:marked_for_destruction?).map { |variant| variant.option_at(index) }.compact_blank.uniq }
    end
  end

  def reserved_units = variants.sum(&:reserved)

  private
    def ensure_original_shape
      return unless original_work?

      self.option_names = []
      self.shipping_class = "art" if new_record? && !shipping_class_changed?
    end

    def original_is_single
      kept = variants.reject(&:marked_for_destruction?)
      errors.add(:base, "原作只能有一個規格") if kept.size > 1
      errors.add(:base, "原作庫存只能是 0 或 1") if kept.any? { |variant| (variant.stock || variant.on_hand) > 1 }
      errors.add(:base, "原作必須追蹤庫存") if kept.any? { |variant| !variant.track_inventory? }
    end

    def schedule_makes_sense
      return unless publish_at && unpublish_at

      errors.add(:unpublish_at, "要晚於上架時間") if unpublish_at <= publish_at
    end

    def option_values_present
      kept = variants.reject(&:marked_for_destruction?)
      errors.add(:base, "有多個規格時，請先填規格名稱（例如尺寸）") if option_names.empty? && kept.size > 1
      return if option_names.empty?

      if kept.any? { |variant| option_names.each_index.any? { |index| variant.option_at(index).blank? } }
        errors.add(:base, "每個規格都要填上 #{option_names.join("、")}")
      end
      combos = kept.map { |variant| option_names.each_index.map { |index| variant.option_at(index) } }
      errors.add(:base, "規格組合重複了") if combos.uniq.size != combos.size
    end

    def sellable_when_active
      return unless status == "active" && !price_on_request?

      errors.add(:base, "上架前要先填售價") if variants.reject(&:marked_for_destruction?).any? { |variant| variant.price.to_i.zero? }
    end
end
