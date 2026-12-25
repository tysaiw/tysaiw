module Admin
  # 挑選視窗用的搜尋。只回傳名稱與縮圖
  class PickersController < BaseController
    permission :content

    def products
      scope = Product.kept.with_card_data
      scope = params[:q].present? ? scope.search(params[:q]).newest : scope.newest
      render json: { records: scope.limit(40).map { |product| helpers.product_record(product) } }
    end

    def collections
      scope = Collection.ordered.includes(:media_asset)
      scope = scope.where("title ILIKE ?", "%#{Collection.sanitize_sql_like(params[:q].to_s)}%") if params[:q].present?
      render json: { records: scope.limit(40).map { |collection| { id: collection.id, title: collection.title, thumb: (helpers.media_path(collection.media_asset.public_id, "thumb") if collection.media_asset), note: collection.published? ? "" : "未公開" } } }
    end
  end
end
