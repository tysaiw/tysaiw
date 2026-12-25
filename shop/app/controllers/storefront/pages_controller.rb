module Storefront
  class PagesController < BaseController
    def show
      @page = Page.find_by!(slug: params[:slug])
      raise ActiveRecord::RecordNotFound unless @page.published? || (staff? && current_user.can?(:content))

      render_template "page", page: @page
    end
  end
end
