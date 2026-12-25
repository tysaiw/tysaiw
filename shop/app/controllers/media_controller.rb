# 圖片。只提供固定尺寸的 WebP，內容不會變所以可以永久快取
class MediaController < ApplicationController
  def show
    asset = MediaAsset.includes(file_attachment: :blob).find_by(public_id: params[:public_id])
    return head(:not_found) unless asset&.file&.attached?

    expires_in 1.year, public: true, immutable: true
    return unless stale?(etag: [ asset.public_id, params[:size] ], last_modified: asset.created_at, public: true)

    send_data asset.variant(params[:size]).processed.download, type: "image/webp", disposition: "inline"
  end
end
