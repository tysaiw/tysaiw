module Storefront
  class PagesController < BaseController
    def show
      @page = Page.find_by!(slug: params[:slug])
      unless @page.published?
        raise ActiveRecord::RecordNotFound unless staff? && current_user.can?(:content)
        @unpublished_preview = "這個頁面還沒公開"
      end

      render_template "page", page: @page
    end
  end
end
