class Collection < ApplicationRecord
  include Sluggable

  belongs_to :media_asset, optional: true
  has_many :collection_products, -> { order(:position, :id) }, dependent: :destroy, inverse_of: :collection
  has_many :products, through: :collection_products

  before_save { self.description = RichText.sanitize(description) }

  validates :title, presence: true, length: { maximum: 80 }
  validates :seo_title, length: { maximum: 120 }
  validates :seo_description, length: { maximum: 300 }

  scope :published, -> { where(published: true) }
  scope :ordered, -> { order(:position, :id) }

  def cover = media_asset || products.merge(Product.on_sale).joins(:product_images).first&.cover
end
