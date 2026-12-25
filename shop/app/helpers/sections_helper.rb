module SectionsHelper
  # placeholders：編輯版型時，還沒填內容的區塊也要看得到、點得到
  def render_sections(sections, placeholders: false)
    safe_join(sections.reject(&:hidden).map do |section|
      html = render("sections/#{section.type}", section:)
      next html unless placeholders && preview? && html.blank?

      section_tag(section, :div, css: "preview-empty") { tag.p("「#{section.label}」還沒有內容", class: "wrap") }
    end)
  end

  def section_tag(section, tag_name = :section, css: nil, **options, &block)
    data = { tone: section["tone"], space: section["space"] }.compact.merge(options.delete(:data) || {})
    data[:section_id] = section.id if preview?
    content_tag(tag_name, capture(&block), class: [ "section", "section--#{section.type.dasherize}", css ], data:, **options)
  end

  # 整頁只有第一個標題是 h1，其餘是 h2
  def section_heading(section, text = section["heading"], css: "section-heading")
    return if text.blank?

    level = @page_heading_used ? :h2 : :h1
    @page_heading_used = true
    content_tag(level, text, class: css)
  end

  def section_intro(section)
    return if section["heading"].blank? && section["text"].blank?

    tag.header(class: "section-intro") { safe_join([ section_heading(section), (tag.p(multiline(section["text"]), class: "section-intro__text") if section["text"].present?) ].compact) }
  end

  def section_button(section, label_key = "button_label", link_key = "button_link", css: "button")
    link_to(section[label_key], section[link_key], class: css) if section[label_key].present? && section[link_key].present?
  end

  def multiline(text) = safe_join(text.to_s.split("\n", -1), tag.br)
  def rich(html) = RichText.sanitize(html).html_safe

  # 版型裡用到的圖片一次查好，不會每個區塊各查一次
  def theme_image(public_id)
    @theme_images ||= MediaAsset.where(public_id: theme_document.image_ids).includes(file_attachment: :blob).index_by(&:public_id)
    @theme_images[public_id]
  end

  def section_collection(section)
    Collection.published.find_by(id: section["collection"]) if section["collection"]
  end

  def section_products(section, fallback:)
    collection = section_collection(section)
    scope = collection ? collection.products.on_sale : fallback.on_sale.newest
    scope.with_card_data.limit(section["limit"]).to_a
  end

  def featured_artwork(section)
    scope = Product.on_sale.with_card_data
    chosen = scope.find_by(id: section["product"]) if section["product"]
    return chosen if chosen

    # 沒指定就挑還買得到的最新原作
    originals = scope.where(kind: "original").newest.limit(12).select(&:cover)
    originals.find { |product| product.original_state == :available } || originals.first || scope.newest.limit(12).find(&:cover)
  end

  def related_products(section, product)
    scope = Product.on_sale.with_card_data.where.not(id: product.id)
    picked =
      case section["source"]
      when "collection" then scope.where(id: CollectionProduct.where(collection_id: product.collection_ids).select(:product_id))
      when "artist" then product.artist_name.present? ? scope.where(artist_name: product.artist_name) : scope.none
      else scope
      end
    found = picked.newest.limit(section["limit"]).to_a
    found.presence || scope.where(kind: product.kind).newest.limit(section["limit"]).to_a
  end
end
