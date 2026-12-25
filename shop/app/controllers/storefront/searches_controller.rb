module Storefront
  class SearchesController < BaseController
    rate_limit to: 60, within: 1.minute, with: :too_many_requests

    def show
      @term = params[:q].to_s.scrub("").strip.first(60)
      scope = @term.empty? ? Product.none : Product.on_sale.search(@term).with_card_data.newest
      @pagination = Pagination.new(scope, page: params[:page], per_page: 24)
    end
  end
end
