module Storefront
  class CheckoutsController < BaseController
    include CheckoutFlow

    layout "checkout"
    rate_limit to: 12, within: 10.minutes, only: :create, with: :too_many_requests
    before_action :require_buyable_cart

    def show
      @form = build_checkout_form(current_cart)
    end

    def create
      place_and_pay(current_cart, view: :show)
    rescue Orders::NothingToBuy
      redirect_to cart_path, alert: "購物車是空的。如果剛剛已經送出，請看信箱裡的訂單信。", status: :see_other
    end

    private
      def require_buyable_cart
        return if current_cart.persisted? && current_cart.lines.any? && current_cart.items_with_products.all?(&:buyable?)

        redirect_to cart_path, status: :see_other
      end
  end
end
