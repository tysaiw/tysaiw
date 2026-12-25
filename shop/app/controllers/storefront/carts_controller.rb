module Storefront
  class CartsController < BaseController
    def show
      @cart = current_cart
    end
  end
end
