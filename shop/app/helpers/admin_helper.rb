module AdminHelper
  STATUS_TONES = {
    # 訂單
    awaiting_payment: "wait", to_ship: "todo", shipped: "ok", completed: "done", refunded: "off", cancelled: "off",
    # 付款與退款
    "pending" => "wait", "awaiting" => "wait", "paid" => "ok", "failed" => "bad", "expired" => "off", "succeeded" => "ok", "unknown" => "bad",
    # 詢價
    "open" => "todo", "quoted" => "wait", "won" => "ok", "closed" => "off"
  }.freeze

  def can?(permission) = current_user.can?(permission)

  def admin_title(title)
    content_for(:title, title)
    title
  end

  # 頁面標題列：上一層連結、標題、右側動作
  def page_head(title, back: nil, note: nil, &actions)
    render "admin/shared/page_head", title: admin_title(title), back:, note:, actions: (capture(&actions) if actions)
  end

  def nav_link(text, path, permission: nil, count: nil, also: [])
    return if permission && !can?(permission)

    root = path == admin_root_path
    current = [ path, *also ].any? { |candidate| root ? request.path == candidate : (request.path == candidate || request.path.start_with?("#{candidate}/")) }
    link_to path, class: "nav__link", aria: { current: ("page" if current) } do
      safe_join([ tag.span(text), (tag.span(count, class: "nav__count") if count.to_i.positive?) ].compact)
    end
  end

  def status(text, tone) = tag.span(text, class: "status status--#{tone}")
  def state_tag(record_label, state) = status(record_label, STATUS_TONES.fetch(state, "off"))

  def product_status(product)
    tone = { "草稿" => "off", "封存" => "off", "已下架" => "off", "排程上架" => "wait" }.fetch(product.display_status, "ok")
    status(product.display_status, tone)
  end

  def thumb(asset, size: 48, alt: "")
    return tag.span(class: "thumb thumb--empty", aria: { hidden: true }) unless asset

    tag.span(class: "thumb") { image_tag(media_path(asset.public_id, "thumb"), alt:, width: size, height: size, loading: "lazy") }
  end

  def when_label(time)
    return "—" unless time

    tag.time(local_time(time), datetime: time.iso8601, title: "#{time_ago_in_words(time)}前")
  end

  # 標題、說明、下一步。列表是空的時候用
  def empty_state(title, text = nil, &action)
    tag.div(class: "empty") { safe_join([ tag.p(title, class: "empty__title"), (tag.p(text) if text), (capture(&action) if action) ].compact) }
  end

  def filter_tabs(options, param: :status, current: params[param].to_s, counts: {})
    tag.nav(class: "tabs", aria: { label: "篩選" }) do
      safe_join(options.map do |value, text|
        link_to(url_for(request.query_parameters.except("page").merge(param => value.presence)), aria: { current: ("true" if value.to_s == current) }) do
          safe_join([ text, (tag.span(counts[value], class: "tabs__count") if counts[value].to_i.positive?) ].compact, " ")
        end
      end)
    end
  end

  # 側邊選單上要處理的數量
  def admin_counts
    @admin_counts ||= {
      orders: (Order.real.to_ship.count if can?(:orders)), inquiries: (Inquiry.open.count if can?(:orders)),
      low_stock: (Variant.low_stock.joins(:product).where(products: { status: "active" }).where.not(products: { kind: "original" }).count if can?(:inventory))
    }
  end

  # 只取看得懂的部分，例如「Chrome，macOS」
  def device_name(user_agent)
    agent = user_agent.to_s
    browser = { "Edg" => "Edge", "OPR" => "Opera", "Firefox" => "Firefox", "Chrome" => "Chrome", "Safari" => "Safari" }.find { |key, _| agent.include?(key) }&.last || "瀏覽器"
    system = { "iPhone" => "iPhone", "iPad" => "iPad", "Android" => "Android", "Windows" => "Windows", "Mac OS X" => "macOS", "Linux" => "Linux" }.find { |key, _| agent.include?(key) }&.last
    [ browser, system ].compact.join("，")
  end

  def audit_action_label(action) = AuditLog::ACTIONS.fetch(action, action)

  # 給 Stimulus 控制器的初始資料，放在不會執行的 JSON 區塊裡
  def json_data(data, **attributes)
    tag.script(ERB::Util.json_escape(data.to_json).html_safe, type: "application/json", **attributes)
  end

  def order_summary(order)
    first = order.order_items.first
    return "—" unless first

    rest = order.item_count - first.quantity
    [ "#{first.full_title}#{" ×#{first.quantity}" if first.quantity > 1}", ("等 #{order.item_count} 件" if rest.positive?) ].compact.join(" ")
  end

  # 訂單第一次進站的來源
  def attribution_label(order)
    source = order.attribution
    named = [ source["utm_source"], source["utm_medium"], source["utm_campaign"] ].compact_blank.join(" / ")
    named.presence || source["referrer"].presence
  end

  EVENT_OUTCOMES = {
    "paid" => "已付款", "already_paid" => "已付款（重複通知，沒有再處理）", "awaiting" => "已取號", "failed" => "付款失敗", "pending" => "還沒付款",
    "amount_mismatch" => "金額不符，沒有認列", "simulated" => "模擬付款，沒有認列"
  }.freeze

  def event_outcome(event) = EVENT_OUTCOMES.fetch(event.outcome, event.outcome)
  def provider_name(code) = code == "manual" ? "人工登記" : Gateways.for(code).label

  def provider_state(provider)
    case provider.state
    when :live then status(provider.modes.one? ? "使用中" : "正式收款中", "ok")
    when :testing then status("測試模式", "wait")
    else status("沒有使用", "off")
    end
  end

  # 範本的配色小圖：牆面、作品、文字、按鈕
  def preset_swatch(preset)
    colors = preset.tokens
    tag.svg(viewBox: "0 0 160 60", class: "preset__swatch", role: "img", aria: { label: "#{preset.name}的配色" }) do
      safe_join([
        tag.rect(width: 160, height: 60, fill: colors["wall"]), tag.rect(y: 46, width: 160, height: 14, fill: colors["panel"]),
        tag.rect(x: 14, y: 14, width: 46, height: 5, fill: colors["ink"]), tag.rect(x: 14, y: 24, width: 32, height: 3, fill: colors["ink"]),
        tag.rect(x: 14, y: 33, width: 22, height: 7, rx: [ colors["corner"].to_i / 4, 3 ].min, fill: colors["button"]),
        tag.rect(x: 98, y: 9, width: 30, height: 33, fill: colors["ink"]), tag.rect(x: 101, y: 12, width: 24, height: 27, fill: colors["panel"]), tag.circle(cx: 113, cy: 24, r: 5, fill: colors["accent"])
      ])
    end
  end

  # 填連結時的建議清單
  def link_suggestions
    @link_suggestions ||= [ [ "首頁", "/" ], [ "所有商品", "/collections/all" ], [ "所有系列", "/collections" ], [ "搜尋", "/search" ], [ "訂單查詢", "/orders/lookup" ] ] +
      Collection.published.ordered.limit(100).map { |collection| [ "系列：#{collection.title}", collection_path(collection) ] } +
      Page.published.order(:title).limit(100).map { |page| [ "頁面：#{page.title}", page_path(page) ] }
  end

  def signed(number) = number.positive? ? "+#{number}" : number.to_s

  # 挑選視窗與系列清單裡的一件商品
  def product_record(product)
    { id: product.id, title: product.title, thumb: (media_path(product.cover.public_id, "thumb") if product.cover), note: "#{product.kind_label}，#{product.display_status}" }
  end

  def product_images_state(product)
    assets = @media_asset_ids ? MediaAsset.where(id: @media_asset_ids).sort_by { |asset| @media_asset_ids.index(asset.id) } : product.images.to_a
    assets.map { |asset| media_payload(asset) }
  end

  def original_options(product)
    Product.where(kind: "original").where.not(id: product.id).order(:title).pluck(:title, :id)
  end

  def stock_summary(product)
    return { sold: "已售出", held: "保留中", available: "1" }.fetch(product.original_state) if product.original_work?
    return "不限量" if product.variants.none?(&:track_inventory?)

    count = product.variants.select(&:track_inventory?).sum(&:available)
    count.zero? ? tag.span("售完", class: "danger-text") : count
  end

  # 規格表的初始資料。存檔失敗重新顯示時，保留使用者剛填的內容
  def variants_state(product)
    kept = product.variants.reject(&:marked_for_destruction?)
    {
      kind: product.kind, options: product.options,
      variants: kept.map do |variant|
        {
          id: variant.id, options: product.option_names.each_index.map { |index| variant.option_at(index).to_s }, price: (variant.price unless variant.new_record? && variant.price.to_i.zero?), compare_at_price: variant.compare_at_price, sku: variant.sku,
          stock: variant.stock || variant.on_hand, stock_seen: variant.stock_seen || variant.on_hand, reserved: variant.reserved, low_stock_threshold: variant.low_stock_threshold,
          media_asset_id: variant.media_asset_id, width_cm: variant.width_cm&.to_f, height_cm: variant.height_cm&.to_f, errors: variant.errors.full_messages
        }
      end
    }
  end

  def media_payload(asset)
    { id: asset.id, public_id: asset.public_id, filename: asset.filename, alt: asset.alt, width: asset.width, height: asset.height,
      thumb: media_path(asset.public_id, "thumb"), url: media_path(asset.public_id, "large") }
  end
end
