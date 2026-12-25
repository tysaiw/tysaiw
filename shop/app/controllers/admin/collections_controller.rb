module Admin
  class CollectionsController < BaseController
    permission :catalog
    before_action :load_collection, only: %i[edit update destroy]

    def index
      @collections = Collection.ordered.includes(:media_asset).to_a
      @sizes = CollectionProduct.group(:collection_id).count
    end

    def new
      @collection = Collection.new
    end

    def create
      @collection = Collection.new(position: Collection.maximum(:position).to_i + 1)
      save("collection.created", :new)
    end

    def edit
    end

    def update = save("collection.updated", :edit)

    def destroy
      @collection.destroy!
      audit("collection.deleted", @collection)
      redirect_to admin_collections_path, notice: "已刪除「#{@collection.title}」，裡面的商品不受影響", status: :see_other
    end

    private
      def load_collection = @collection = Collection.find_by!(slug: params[:slug])

      def save(action, view)
        @collection.assign_attributes(params.expect(collection: %i[title slug description published media_asset_id seo_title seo_description]))
        @collection.media_asset_id = nil unless MediaAsset.exists?(id: @collection.media_asset_id)
        ids = id_list(params.dig(:collection, :product_ids))
        if @collection.valid?
          Collection.transaction { @collection.save! && sync_products(ids) }
          audit(action, @collection)
          redirect_to edit_admin_collection_path(@collection), notice: "已儲存", status: :see_other
        else
          @picked = Product.where(id: ids).with_card_data.sort_by { |product| ids.index(product.id) }
          render view, status: :unprocessable_content
        end
      end

      def sync_products(ids)
        wanted = Product.where(id: ids).pluck(:id).sort_by { |id| ids.index(id) }
        @collection.collection_products.where.not(product_id: wanted).delete_all
        existing = @collection.collection_products.reload.index_by(&:product_id)
        wanted.each_with_index { |id, position| (existing[id] || @collection.collection_products.build(product_id: id)).update!(position:) }
      end
  end
end
