module Admin
  class ProductsController < BaseController
    permission :catalog
    before_action :load_product, only: %i[edit update destroy duplicate]

    FILTERS = { "" => "全部", "on_sale" => "上架中", "scheduled" => "排程", "draft" => "草稿", "ended" => "已下架", "archived" => "封存" }.freeze
    FIELDS = %i[title subtitle slug description status publish_at unpublish_at price_on_request shipping_class seo_title seo_description
      artist_name artwork_year medium height_cm width_cm depth_cm framing signature_note certificate original_id].freeze
    VARIANT_FIELDS = %i[id _destroy option1 option2 option3 price compare_at_price sku stock stock_seen track_inventory low_stock_threshold media_asset_id width_cm height_cm].freeze

    def index
      scope = filtered(params[:status].to_s)
      scope = scope.where(kind: params[:kind]) if Product::KINDS.key?(params[:kind])
      scope = scope.search(params[:q]) if params[:q].present?
      @page = paginate(scope.with_card_data.order(updated_at: :desc, id: :desc))
      @counts = { "on_sale" => Product.on_sale.count, "scheduled" => Product.scheduled.count, "draft" => Product.where(status: "draft").count, "ended" => Product.ended.count }
      @collections = Collection.ordered
    end

    def new
      kind = Product::KINDS.key?(params[:kind]) ? params[:kind] : "standard"
      @product = Product.new(kind:, shipping_class: kind == "original" ? "art" : "standard")
      @product.variants.build(track_inventory: kind != "print", stock: kind == "original" ? 1 : 0)
    end

    def create
      @product = Product.new(kind: Product::KINDS.key?(params.dig(:product, :kind)) ? params.dig(:product, :kind) : "standard")
      if save_product
        audit("product.created", @product)
        redirect_to edit_admin_product_path(@product), notice: saved_message, status: :see_other
      else
        render :new, status: :unprocessable_content
      end
    end

    def edit
    end

    def update
      before = @product.display_status
      if save_product
        after = @product.reload.display_status
        audit("product.updated", @product, **({ "狀態" => "#{before} → #{after}" } if before != after).to_h)
        redirect_to edit_admin_product_path(@product), notice: saved_message, status: :see_other
      else
        render :edit, status: :unprocessable_content
      end
    end

    def destroy
      @product.destroy!
      audit("product.deleted", @product)
      redirect_to admin_products_path, notice: "已刪除「#{@product.title}」", status: :see_other
    rescue ActiveRecord::RecordNotDestroyed
      redirect_to edit_admin_product_path(@product), alert: "還有未付款的訂單保留著這件商品，等訂單付款或取消後再刪", status: :see_other
    end

    def duplicate
      copy = Catalog::DuplicateProduct.call(@product)
      audit("product.duplicated", copy, "來源" => @product.title)
      redirect_to edit_admin_product_path(copy), notice: "已複製成草稿", status: :see_other
    end

    # 勾選多件一起上架、下架、封存或放進系列
    def bulk
      products = Product.where(id: id_list(params[:ids], limit: 200)).includes(:variants).to_a
      failed = []
      done = products.count do |product|
        apply_bulk(product)
        audit("product.#{bulk_operation}", product)
        true
      rescue ActiveRecord::RecordInvalid => error
        failed << "「#{product.title}」#{error.record.errors.full_messages.first}"
        false
      end
      flash[:notice] = "#{done} 件已#{BULK.fetch(bulk_operation)}" if done.positive?
      flash[:alert] = failed.first(5).join("；") if failed.any?
      redirect_back_or_to admin_products_path, status: :see_other
    end

    BULK = { "published" => "上架", "unpublished" => "下架", "archived" => "封存", "collected" => "加入系列" }.freeze

    private
      def load_product = @product = Product.includes(:variants, product_images: :media_asset).find_by!(slug: params[:slug])

      def filtered(filter)
        case filter
        when "on_sale" then Product.on_sale
        when "scheduled" then Product.scheduled
        when "ended" then Product.ended
        when "draft", "archived" then Product.where(status: filter)
        else Product.kept
        end
      end

      def save_product
        given = params.require(:product)
        @media_asset_ids = id_list(given[:media_asset_ids], limit: 30)
        @collection_ids = id_list(given[:collection_ids])
        Catalog::SaveProduct.call(product: @product, attributes: product_attributes, user: current_user, media_asset_ids: @media_asset_ids, collection_ids: @collection_ids)
      end

      def product_attributes
        attributes = params.expect(product: [ *FIELDS, option_names: [], variants_attributes: [ VARIANT_FIELDS ] ]).to_h
        attributes["original_id"] = (Product.where(kind: "original").find_by(id: attributes["original_id"])&.id if @product.print?)
        attributes["option_names"] ||= []
        rows = attributes["variants_attributes"]
        rows = rows.values if rows.is_a?(Hash)
        attributes["variants_attributes"] = Array(rows).first(150).each_with_index.map do |row, position|
          row["price"] = 0 if row["price"].blank? && row["_destroy"].blank?
          row["media_asset_id"] = nil unless @media_asset_ids.include?(row["media_asset_id"].to_i)
          row.merge("position" => position)
        end
        attributes
      end

      def saved_message
        return "已儲存" unless @product.status == "active"

        { "上架" => "已儲存，商品在架上", "排程上架" => "已儲存，會在 #{helpers.local_time(@product.publish_at)} 上架", "已下架" => "已儲存，但下架時間已經過了，前台看不到" }.fetch(@product.display_status, "已儲存")
      end

      def bulk_operation
        @bulk_operation ||= BULK.key?(params[:operation]) ? params[:operation] : raise(ActionController::BadRequest, "未知的動作")
      end

      def apply_bulk(product)
        case bulk_operation
        when "published" then product.put_on_sale!
        when "unpublished" then product.update!(status: "draft")
        when "archived" then product.update!(status: "archived")
        when "collected"
          collection = Collection.find(params[:collection_id])
          position = collection.collection_products.maximum(:position).to_i + 1
          collection.collection_products.create_with(position:).find_or_create_by!(product:)
        end
      end
  end
end
