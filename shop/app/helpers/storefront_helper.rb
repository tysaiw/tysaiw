module StorefrontHelper
  def store = @store ||= StoreSetting.current

  def menu_items(handle)
    @menus ||= Menu.all.index_by(&:handle)
    @menus[handle]&.tree || []
  end

  def page_title = [ content_for(:title).presence, store.name ].compact.join("｜")

  # 外部連結才開新分頁
  def smart_link(label, url, **options, &block)
    external = url.to_s.match?(/\Ahttps?:/) && !url.start_with?(request.base_url)
    options = options.merge(target: "_blank", rel: "noopener") if external
    block ? link_to(url, **options, &block) : link_to(label, url, **options)
  end

  def price_label(product)
    return "洽詢" if product.price_on_request?

    low, high = product.price_range
    low == high ? money(low) : "#{money(low)} 起"
  end

  # 紅點：已售出；半紅點：保留中
  def status_dot(state)
    return unless state.in?(%i[sold held])

    tag.span(class: "dot dot--#{state}", aria: { hidden: true })
  end

  def original_state_label(state) = { sold: "已售出", held: "保留中" }[state]

  # 商品格與展牌上的第二行：作品顯示媒材，規格品顯示有哪些選擇
  def product_meta(product)
    if product.artwork?
      [ product.artist_name.presence, product.medium.presence ].compact.join("，")
    elsif product.option_names.any?
      product.options.filter_map { |option| "#{option[:values].size} 種#{option[:name]}" if option[:values].size > 1 }.join("、").presence || product.subtitle
    else
      product.subtitle
    end
  end

  def artwork_facts(product)
    {
      "創作者" => product.artist_name, "年份" => product.artwork_year, "媒材" => product.medium, "尺寸" => product.dimensions_label,
      "裱框" => product.framing, "簽名" => product.signature_note, "保證書" => ("附保證書" if product.certificate?)
    }.compact_blank
  end

  # 商品頁的規格切換資料
  def variants_payload(product)
    product.variants.map do |variant|
      {
        options: product.option_names.each_index.map { |index| variant.option_at(index) }, price: money(variant.price), sku: variant.sku,
        compare: (money(variant.compare_at_price) if variant.discounted?), available: variant.in_stock?, max: variant.max_quantity,
        low: (variant.available if variant.track_inventory? && variant.in_stock? && variant.available <= 3),
        image: variant.media_asset&.public_id, width: variant.width_cm&.to_f, height: variant.height_cm&.to_f
      }.compact
    end
  end

  def json_ld(data)
    tag.script(ERB::Util.json_escape(data.compact.to_json).html_safe, type: "application/ld+json")
  end

  def product_json_ld(product)
    offers = product.price_on_request? ? nil : product.variants.map do |variant|
      { "@type": "Offer", price: variant.price, priceCurrency: "TWD", sku: variant.sku, url: product_url(product),
        availability: "https://schema.org/#{variant.in_stock? ? "InStock" : "OutOfStock"}" }.compact
    end
    {
      "@context": "https://schema.org", "@type": product.artwork? ? %w[Product VisualArtwork] : "Product", name: product.title,
      description: RichText.plain(product.description, length: 300).presence, image: product.images.first(4).map { |asset| media_url_for(asset) }.presence,
      creator: ({ "@type": "Person", name: product.artist_name } if product.artist_name.present?), artMedium: product.medium.presence, offers:
    }
  end

  def pagination_links(pagination, **params)
    return unless pagination.many?

    render "shared/pagination", pagination:, params:
  end

  def order_state_class(order) = "state state--#{order.state.to_s.dasherize}"
end
