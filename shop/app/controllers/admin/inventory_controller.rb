module Admin
  class InventoryController < BaseController
    permission :inventory

    FILTERS = { "" => "全部", "low" => "快賣完", "out" => "售完" }.freeze
    MODES = { "receive" => "進貨", "remove" => "報廢或遺失", "count" => "盤點" }.freeze

    def index
      scope = Variant.tracked.joins(:product).merge(Product.kept).includes(:media_asset, product: { product_images: :media_asset })
      scope = scope.low_stock.where.not(products: { kind: "original" }) if params[:status] == "low"
      scope = scope.where("variants.on_hand - variants.reserved <= 0") if params[:status] == "out"
      if params[:q].present?
        term = "%#{Variant.sanitize_sql_like(params[:q])}%"
        scope = scope.where("products.title ILIKE :term OR variants.sku ILIKE :term", term:)
      end
      @page = paginate(scope.order("products.title", "products.id", :position, :id), per_page: 50)
    end

    def show
      @variant = Variant.includes(:product).find(params[:id])
      @page = paginate(@variant.inventory_movements.recent.includes(:order, :user), per_page: 50)
    end

    def adjust
      variant = Variant.includes(:product).find(params[:id])
      before = variant.on_hand
      apply(variant)
      variant.reload
      audit("inventory.adjusted", variant, "數量" => "#{before} → #{variant.on_hand}") if variant.on_hand != before
      redirect_back_or_to admin_inventory_path(variant), notice: "「#{variant.full_title}」現有 #{variant.on_hand} 件", status: :see_other
    rescue Inventory::InsufficientStock, InvalidQuantity => error
      redirect_back_or_to admin_inventory_path(variant), alert: error.message, status: :see_other
    end

    class InvalidQuantity < StandardError; end

    private
      def apply(variant)
        note = params[:note].to_s.strip.first(200)
        ensure_single!(variant)
        case params[:mode]
        when "receive" then Inventory::Ledger.receive!(variant, quantity(minimum: 1), user: current_user, note:)
        when "remove" then Inventory::Ledger.adjust!(variant, -quantity(minimum: 1), user: current_user, note: note.presence || "報廢或遺失")
        when "count" then Inventory::Ledger.set_on_hand!(variant, quantity(minimum: 0), user: current_user, note:)
        # 清單上直接改數字。以打開頁面時看到的數量算差額，期間有人下單也不會算錯
        when "inline" then Inventory::Ledger.adjust!(variant, quantity(minimum: 0) - Integer(params[:seen], exception: false).to_i, user: current_user, note: "清單上修改")
        else raise InvalidQuantity, "請選擇要做的調整"
        end
      end

      def quantity(minimum:)
        value = Integer(params[:quantity].to_s.strip, exception: false)
        raise InvalidQuantity, "數量要是 #{minimum} 以上的整數" unless value&.between?(minimum, 1_000_000)

        value
      end

      # 原作只有一件，不能進貨成兩件
      def ensure_single!(variant)
        return unless variant.product.original_work?

        target = { "receive" => variant.on_hand + quantity(minimum: 0), "count" => quantity(minimum: 0), "inline" => quantity(minimum: 0) }[params[:mode]]
        raise InvalidQuantity, "原作只有一件，數量只能是 0 或 1" if target.to_i > 1
      end
  end
end
