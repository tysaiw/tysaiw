module Storefront
  # 信裡的訂單連結。把權杖換成 cookie 後立刻轉到乾淨的網址，權杖不會留在分析工具或 Referer 裡
  class OrderAccessesController < BaseController
    without_tracking
    skip_before_action :ensure_store_open, :remember_visit_source, raise: false
    rate_limit to: 30, within: 10.minutes, with: :too_many_requests

    def show
      response.headers["Referrer-Policy"] = "no-referrer"
      order = Order.find_by!(access_token: params[:token].to_s)
      grant_order_access(order)
      redirect_to order_path(order), status: :see_other
    end
  end
end
