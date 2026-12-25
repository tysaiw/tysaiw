module Storefront
  class HomeController < BaseController
    def show
      render_template "home"
    end
  end
end
