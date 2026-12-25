module Admin
  class AnalyticsController < BaseController
    permission :analytics

    def show
      @report = Analytics::Report.new(days: params[:days].to_i)
      @products = Product.where(id: @report.products.filter_map(&:first)).with_card_data.index_by(&:id)
      @integrations = Integration.all.to_a
    end
  end
end
