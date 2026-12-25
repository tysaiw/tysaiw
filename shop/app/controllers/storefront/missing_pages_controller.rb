module Storefront
  # 沒有對應頁面的網址。用商店自己的版型回 404，客人還能從選單或搜尋繼續逛
  class MissingPagesController < BaseController
    skip_before_action :remember_visit_source, raise: false

    def show = render_not_found
  end
end
