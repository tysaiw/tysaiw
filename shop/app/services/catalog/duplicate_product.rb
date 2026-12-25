module Catalog
  # 複製成草稿。貨號與庫存不帶過去，避免重複
  class DuplicateProduct
    COPIED = %w[kind subtitle description price_on_request option_names shipping_class artist_name artwork_year medium height_cm width_cm depth_cm framing signature_note certificate original_id].freeze
    VARIANT = %w[option1 option2 option3 price compare_at_price track_inventory low_stock_threshold width_cm height_cm media_asset_id position].freeze

    def self.call(product)
      Product.transaction do
        copy = Product.new(product.attributes.slice(*COPIED).merge(title: "#{product.title.first(114)}（副本）", status: "draft"))
        product.variants.each { |variant| copy.variants.build(variant.attributes.slice(*VARIANT)) }
        copy.save!
        product.product_images.each { |image| copy.product_images.create!(media_asset_id: image.media_asset_id, position: image.position) }
        product.collection_products.each { |link| copy.collection_products.create!(collection_id: link.collection_id, position: link.position + 1) }
        copy
      end
    end
  end
end
