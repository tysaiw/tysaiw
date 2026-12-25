class CollectionProduct < ApplicationRecord
  belongs_to :collection, inverse_of: :collection_products
  belongs_to :product
end
