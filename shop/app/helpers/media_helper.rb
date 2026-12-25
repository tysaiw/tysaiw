module MediaHelper
  # 帶 srcset 的圖片。寬高屬性讓瀏覽器先留好位置，載入時版面不會跳
  def media_image(asset, sizes: "100vw", alt: nil, eager: false, **options)
    return tag.span(class: "no-image", aria: { hidden: true }) unless asset

    sources = MediaAsset::SIZES.keys.map { |size| [ asset.width_at(size), media_path(asset.public_id, size) ] }.uniq(&:first)
    image_tag media_path(asset.public_id, "medium"),
      srcset: sources.map { |width, path| "#{path} #{width}w" }.join(", "), sizes:, width: asset.width, height: asset.height,
      alt: alt || asset.alt, loading: eager ? "eager" : "lazy", fetchpriority: ("high" if eager), decoding: "async", **options
  end

  def media_url_for(asset, size = "large") = media_url(asset.public_id, size)
end
