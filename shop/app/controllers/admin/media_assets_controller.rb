module Admin
  class MediaAssetsController < BaseController
    permission :content
    rate_limit to: 120, within: 5.minutes, only: :create, by: -> { "user-#{current_user&.id}" }

    def index
      scope = MediaAsset.recent.includes(file_attachment: :blob)
      if params[:q].present?
        term = "%#{MediaAsset.sanitize_sql_like(params[:q])}%"
        scope = scope.where("filename ILIKE :term OR alt ILIKE :term", term:)
      end
      @page = paginate(scope, per_page: 40)
      respond_to do |format|
        format.html
        format.json { render json: { assets: @page.records.map { |asset| helpers.media_payload(asset) }, more: @page.next.present? } }
      end
    end

    def create
      upload = params[:file]
      raise MediaAsset::InvalidUpload, "沒有收到檔案" unless upload.respond_to?(:tempfile)

      asset = MediaAsset.ingest!(upload, user: current_user)
      audit("media.uploaded", asset)
      render json: helpers.media_payload(asset), status: :created
    rescue MediaAsset::InvalidUpload => error
      render json: { error: error.message }, status: :unprocessable_content
    end

    def update
      asset = MediaAsset.find(params[:id])
      asset.update!(params.expect(media_asset: [ :alt ]))
      audit("media.updated", asset)
      redirect_back_or_to admin_media_assets_path, notice: "已更新替代文字", status: :see_other
    end

    def destroy
      asset = MediaAsset.find(params[:id])
      places = asset.used_in
      if places.any?
        redirect_back_or_to admin_media_assets_path, alert: "這張圖還用在#{places.join("、")}，先換掉再刪", status: :see_other
      else
        asset.destroy!
        audit("media.deleted", asset)
        redirect_back_or_to admin_media_assets_path, notice: "已刪除", status: :see_other
      end
    end
  end
end
