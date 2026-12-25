class ProductImage < ApplicationRecord
  belongs_to :product, inverse_of: :product_images
  belongs_to :media_asset
end
