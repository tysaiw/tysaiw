module Catalog
  # 存商品。欄位、規格、圖片、系列、庫存一次完成，其中一項失敗就整個不存
  class SaveProduct
    def self.call(...) = new(...).call

    def initialize(product:, attributes:, user:, media_asset_ids: nil, collection_ids: nil)
      @product = product
      @attributes = attributes
      @media_asset_ids = media_asset_ids
      @collection_ids = collection_ids
      @user = user
    end

    def call
      @product.assign_attributes(@attributes)
      Product.transaction do
        @product.save!
        sync_images if @media_asset_ids
        sync_collections if @collection_ids
        apply_stock
      end
      true
    rescue ActiveRecord::RecordInvalid
      false
    rescue ActiveRecord::RecordNotDestroyed => error
      add_error(error.record.errors.full_messages.first || "有規格不能刪除")
    rescue ActiveRecord::InvalidForeignKey
      add_error("用到的圖片已經被刪除，請重新選圖")
    rescue ActiveRecord::RecordNotUnique
      add_error("規格組合或貨號重複了")
    rescue Inventory::InsufficientStock => error
      add_error(error.message)
    end

    private
      def add_error(message)
        @product.errors.add(:base, message)
        false
      end

      def sync_images
        wanted = MediaAsset.where(id: @media_asset_ids).pluck(:id).sort_by { |id| @media_asset_ids.index(id) }
        @product.product_images.where.not(media_asset_id: wanted).delete_all
        existing = @product.product_images.reload.index_by(&:media_asset_id)
        wanted.each_with_index { |id, position| (existing[id] || @product.product_images.build(media_asset_id: id)).update!(position:) }
        @product.variants.where.not(media_asset_id: [ nil, *wanted ]).update_all(media_asset_id: nil)
        @product.product_images.reset
      end

      def sync_collections
        wanted = Collection.where(id: @collection_ids).pluck(:id)
        @product.collection_products.where.not(collection_id: wanted).delete_all
        (wanted - @product.collection_products.pluck(:collection_id)).each do |collection_id|
          position = CollectionProduct.where(collection_id:).maximum(:position).to_i + 1
          @product.collection_products.create!(collection_id:, position:)
        end
        @product.collection_products.reset
      end

      def apply_stock
        @product.variants.reject(&:destroyed?).each do |variant|
          next if variant.stock.nil? || !variant.track_inventory?

          Inventory::Ledger.adjust!(variant, variant.stock - variant.stock_seen.to_i, user: @user, note: "編輯商品")
        end
      end
  end
end
