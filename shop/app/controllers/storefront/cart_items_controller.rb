module Storefront
  class CartItemsController < BaseController
    rate_limit to: 60, within: 1.minute, with: :too_many_requests

    def create
      product = Product.on_sale.includes(:variants).find_by!(slug: params.require(:product))
      variant = pick_variant(product)
      return respond(product, "請先選擇規格", ok: false) unless variant
      return respond(product, "這件作品請用詢價表單聯絡我們", ok: false) if product.price_on_request?

      added = variant.in_stock? ? persisted_cart.add(variant, params[:quantity].to_i.clamp(1, Variant::MAX_PER_ORDER)) : 0
      return respond(product, variant.in_stock? ? "購物車裡已經是目前的庫存上限了" : "已經售完了", ok: false) if added.zero?

      respond(product, "已放進購物車", ok: true, variant:, added:)
    end

    def update
      current_cart.set_quantity(item, params[:quantity].to_i)
      redirect_to cart_path, status: :see_other
    end

    def destroy
      current_cart.set_quantity(item, 0)
      redirect_to cart_path, status: :see_other
    end

    private
      def item = current_cart.cart_items.find(params[:id])

      # 規格由選項的值決定，沒有 JavaScript 也選得到
      def pick_variant(product)
        return product.variants.first if product.option_names.empty?

        chosen = Array.wrap(params[:options]&.to_unsafe_h&.sort_by { |index, _| index.to_i }&.map(&:last)).map(&:to_s)
        product.variants.find { |variant| product.option_names.each_index.all? { |index| variant.option_at(index).to_s == chosen[index].to_s } }
      end

      def respond(product, message, ok:, variant: nil, added: 0)
        respond_to do |format|
          format.json do
            @cart_count = nil
            render json: { ok:, message:, count: cart_count, title: variant&.full_title, added:, total: (helpers.money(variant.price * added) if variant) }.compact,
              status: ok ? :ok : :unprocessable_content
          end
          format.html { ok ? redirect_to(cart_path, status: :see_other) : redirect_to(product_path(product), alert: message, status: :see_other) }
        end
      end
  end
end
