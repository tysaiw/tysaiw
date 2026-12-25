module Storefront
  class ProductsController < BaseController
    def show
      @product = Product.includes(:collections, variants: { media_asset: { file_attachment: :blob } }, product_images: { media_asset: { file_attachment: :blob } })
        .find_by!(slug: params[:slug])

      # 還沒上架的商品只有後台的人看得到
      unless @product.on_sale?
        raise ActiveRecord::RecordNotFound unless staff? && current_user.can?(:catalog)
        @unpublished_preview = true
      end

      render_template @product.artwork? ? "artwork" : "product", product: @product
    end
  end
end
