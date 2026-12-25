module AnalyticsHelper
  INTEGRATION_STATES = { off: [ "沒有連接", "off" ], choosing: [ "還沒選資源", "wait" ], failing: [ "上次更新失敗", "bad" ], working: [ "正常更新中", "ok" ] }.freeze
  # GA4 的預設管道，用後台中文版的名稱
  CHANNELS = {
    "Direct" => "直接", "Organic Search" => "自然搜尋", "Paid Search" => "付費搜尋", "Organic Social" => "自然社群", "Paid Social" => "付費社群",
    "Referral" => "推薦連結", "Email" => "電子郵件", "Display" => "多媒體廣告", "Cross-network" => "跨聯播網", "Organic Shopping" => "自然購物", "Paid Shopping" => "付費購物",
    "Organic Video" => "自然影片", "Paid Video" => "付費影片", "Paid Other" => "其他付費", "Affiliates" => "聯盟行銷", "SMS" => "簡訊", "Unassigned" => "未分類", "(other)" => "其他"
  }.freeze

  def integration_state(integration) = status(*INTEGRATION_STATES.fetch(integration.state))
  def channel_name(name) = CHANNELS.fetch(name, name)

  # 已經讀到清單就用選的，沒有的話讓人自己填編號
  def target_field(integration, key, options:, label:, hint: nil, placeholder: nil, none: "不使用")
    current = integration.config[key]
    list = integration.options(options)
    id = "config_#{key}"
    input = if list.any?
      list += [ [ current, current ] ] if current.present? && list.none? { |value, _| value == current }
      select_tag("config[#{key}]", options_for_select(list.map { |value, title| [ [ title.presence, value.sub(%r{\A(properties/|act_)}, "") ].compact.uniq.join("　"), value ] }, current), include_blank: none, id:)
    else
      text_field_tag("config[#{key}]", current.to_s.sub(%r{\A(properties/|act_)}, ""), id:, placeholder:, class: "mono", autocomplete: "off", spellcheck: false)
    end
    tag.div(class: "field") { safe_join([ label_tag(id, label), input, (tag.p(hint, class: "field__hint") if hint) ].compact) }
  end

  # 憑證欄位。已經存過的只顯示「已儲存」，不把內容送回瀏覽器
  def secret_field(integration, key, label:, hint: nil)
    saved = integration.credentials[key].present?
    tag.div(class: "field") do
      safe_join([
        label_tag("credentials_#{key}", label),
        text_field_tag("credentials[#{key}]", (integration.credentials[key] if key == "client_id"), id: "credentials_#{key}", placeholder: ("已儲存，留空就不改" if saved && key != "client_id"),
          class: "mono", autocomplete: "off", autocapitalize: "none", spellcheck: false, maxlength: 1000),
        (tag.p(hint, class: "field__hint") if hint)
      ].compact)
    end
  end

  def amount(value, currency = "TWD")
    return "—" if value.nil?

    currency == "TWD" ? money(value) : "#{currency} #{number_with_delimiter(value.to_i)}"
  end

  # 走勢圖左邊的大數字，幣別縮小放前面
  def ledger_amount(value, currency = "TWD")
    return if value.nil?

    safe_join([ tag.small(currency == "TWD" ? "NT$" : "#{currency} "), number_with_delimiter(value.to_i) ])
  end

  def percent(rate, digits: 1) = rate ? "#{(rate * 100).round(digits).then { |value| value == value.to_i ? value.to_i : value }}%" : "—"

  # 「比前 28 天多 12%」。台灣看盤習慣紅漲綠跌、和一般網站相反，所以只用文字，不靠顏色表示好壞
  def change_text(change, days)
    return "前 #{days} 天的資料不夠，還不能比" if change.nil?

    size = (change.abs * 100).round
    size.zero? ? "和前 #{days} 天一樣" : "比前 #{days} 天#{change.positive? ? "多" : "少"} #{number_with_delimiter(size)}%"
  end

  # 橫條。左邊貼齊基準線所以是直角，右邊是圓角。寬度用 SVG 屬性，不需要行內樣式
  def share_bar(share)
    width = (share.to_f.clamp(0, 1) * 100).round(2)
    tag.svg(class: "share-bar", width: "100%", height: 8, aria: { hidden: true }) do
      tag.svg(width: "#{width}%", height: 8) { safe_join([ tag.rect(width: "100%", height: 8, rx: 4), tag.rect(width: "50%", height: 8) ]) } if width.positive?
    end
  end

  # 三種商品各佔多少，一條分段的橫條。段與段之間留 2px 的底色
  def split_bar(parts)
    total = parts.sum(&:last).to_f
    offset = 0
    tag.svg(class: "split-bar", width: "100%", height: 10, role: "img", aria: { label: parts.map { |_, name, value| "#{name} #{percent(value / total, digits: 0)}" }.join("、") }) do
      safe_join(parts.each_with_index.flat_map do |(kind, _, value), index|
        x, width = offset, value / total * 100
        offset += width
        [ tag.rect(x: "#{x.round(2)}%", width: "#{width.round(2)}%", height: 10, class: "kind-#{kind}"), (tag.rect(x: "#{x.round(2)}%", width: 2, height: 10, class: "split-bar__gap") if index.positive?) ].compact
      end)
    end
  end

  # 每日走勢圖的資料。沒有資料的日子是 null，圖上留空
  def ledger_data(report)
    range = report.range
    row = ->(key, kind, series, unit = "count") { { key:, kind:, unit:, values: series.daily(range) } }
    rows = [ row.("revenue", "columns", report.revenue, "TWD").merge(orders: report.orders.daily(range)) ]
    rows << row.("spend", "columns", report.spend, report.spend_currency) if report.data?("meta")
    rows << row.("sessions", "line", report.sessions) if report.data?("ga4")
    rows << row.("clicks", "line", report.clicks) if report.data?("gsc")
    { dates: range.map(&:iso8601), rows: }
  end

  def sync_note(report, source, name)
    time = report.updated_at(source)
    "#{name} #{time ? "#{time.to_date == Date.current ? "今天" : local_time(time, "%-m/%-d")} #{local_time(time, "%H:%M")} 更新" : "還沒有資料"}"
  end
end
