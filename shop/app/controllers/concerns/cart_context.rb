module CartContext
  extend ActiveSupport::Concern

  included { helper_method :cart_count }

  private
    def current_cart
      @current_cart ||= (Cart.find_by(id: cookies.signed[:cart_id]) if cookies.signed[:cart_id]) || Cart.new
    end

    # 真的要放東西進去時才建立購物車，爬蟲不會塞滿資料表
    def persisted_cart
      return current_cart if current_cart.persisted?

      current_cart.save!
      cookies.signed[:cart_id] = { value: current_cart.id, expires: 60.days, httponly: true, same_site: :lax, secure: Rails.env.production? }
      current_cart
    end

    def cart_count = @cart_count ||= current_cart.persisted? ? current_cart.cart_items.sum(:quantity) : 0
end
