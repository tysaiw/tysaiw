module Storefront
  class CollectionsController < BaseController
    SORTS = { "newest" => "最新上架", "price_asc" => "價格低到高", "price_desc" => "價格高到低", "title" => "名稱" }.freeze
    KINDS = { "standard" => "選品", "original" => "原作", "print" => "複製畫" }.freeze

    def index
      @collections = Collection.published.ordered.includes(media_asset: { file_attachment: :blob })
    end

    def show
      @collection = params[:slug] == "all" ? all_products : Collection.published.find_by!(slug: params[:slug])
      render_template "collection", listing: Listing.new(@collection, params, per_page:)
    end

    private
      # 一個系列的商品清單，加上篩選、排序與分頁
      class Listing
        attr_reader :collection, :kind, :sort, :in_stock

        def initialize(collection, params, per_page:)
          @collection = collection
          @kind = params[:kind].to_s.presence_in(KINDS.keys)
          @sort = params[:sort].to_s.presence_in(SORTS.keys)
          @in_stock = params[:in_stock] == "1"
          @page = params[:page]
          @per_page = per_page
        end

        def kinds = @kinds ||= KINDS.slice(*base.reorder(nil).distinct.pluck(:kind))
        def filters = { kind:, sort:, in_stock: ("1" if in_stock) }.compact
        def pagination = @pagination ||= Pagination.new(filtered, page: @page, per_page: @per_page)

        private
          def base = collection.persisted? ? collection.products.on_sale : Product.on_sale

          def filtered
            scope = base.with_card_data
            scope = scope.where(kind:) if kind
            scope = scope.where("EXISTS (SELECT 1 FROM variants WHERE variants.product_id = products.id AND (NOT track_inventory OR on_hand > reserved))") if in_stock
            case sort
            when "price_asc" then scope.reorder(Arel.sql("(SELECT MIN(price) FROM variants WHERE variants.product_id = products.id) ASC"), id: :desc)
            when "price_desc" then scope.reorder(Arel.sql("(SELECT MIN(price) FROM variants WHERE variants.product_id = products.id) DESC"), id: :desc)
            when "title" then scope.reorder(:title, :id)
            when "newest" then scope.reorder(nil).newest
            else collection.persisted? ? scope.reorder("collection_products.position", "collection_products.id") : scope.newest
            end
          end
      end

      def all_products = Collection.new(title: "所有商品", slug: "all")

      def per_page
        main = theme_document.template("collection").find { |section| section.type == "main_collection" }
        main ? main["per_page"].to_i : 24
      end
  end
end
