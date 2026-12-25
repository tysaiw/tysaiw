module Storefront
  # 找回訂單連結：只寄到下單時的信箱，而且不透露訂單存不存在
  class OrderLookupsController < BaseController
    skip_before_action :ensure_store_open
    rate_limit to: 5, within: 10.minutes, only: :create, with: :too_many_requests

    def new; end

    def create
      number = params[:number].to_s.strip.upcase.first(20)
      email = params[:email].to_s.strip.downcase.first(254)
      order = Order.find_by(number:, email:) if number.present? && email.present?
      OrderMailer.with(order:).access_link.deliver_later if order
      redirect_to order_lookup_path(sent: 1), status: :see_other
    end
  end
end
