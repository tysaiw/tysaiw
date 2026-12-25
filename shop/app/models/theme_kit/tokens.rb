module ThemeKit
  # 整站共用的設計樣式：顏色、字型、留白。輸出成 CSS 變數
  module Tokens
    SANS = '"PingFang TC", "Microsoft JhengHei", "Noto Sans TC", system-ui, sans-serif'.freeze
    SERIF = '"Songti TC", "PMingLiU", "Noto Serif TC", serif'.freeze

    Font = Data.define(:label, :family, :google, :fallback, :weights)
    SERIF_LATIN = %w[newsreader literata].freeze

    # 只能從這裡挑，字型名稱不會直接來自使用者輸入
    FONTS = {
      "system" => Font.new("系統黑體（載入最快）", nil, nil, SANS, [ 400, 700 ]),
      "noto_sans" => Font.new("思源黑體", "Noto Sans TC", "Noto+Sans+TC:wght@300..900", SANS, (300..900).step(100).to_a),
      "chiron_hei" => Font.new("昭源黑體", "Chiron Hei HK", "Chiron+Hei+HK:wght@300..900", SANS, (300..900).step(100).to_a),
      "chocolate" => Font.new("朱古力黑體", "Chocolate Classical Sans", "Chocolate+Classical+Sans", SANS, [ 400 ]),
      "chiron_round" => Font.new("昭源圓體", "Chiron GoRound TC", "Chiron+GoRound+TC:wght@300..900", SANS, (300..900).step(100).to_a),
      "huninn" => Font.new("粉圓", "Huninn", "Huninn", SANS, [ 400 ]),
      "noto_serif" => Font.new("思源宋體", "Noto Serif TC", "Noto+Serif+TC:wght@300..900", SERIF, (300..900).step(100).to_a),
      "chiron_sung" => Font.new("昭源宋體", "Chiron Sung HK", "Chiron+Sung+HK:wght@300..900", SERIF, (300..900).step(100).to_a),
      "cactus" => Font.new("仙人掌明體", "Cactus Classical Serif", "Cactus+Classical+Serif", SERIF, [ 400 ]),
      "wenkai" => Font.new("霞鶩文楷", "LXGW WenKai TC", "LXGW+WenKai+TC:wght@400;700", SERIF, [ 400, 700 ]),
      "iansui" => Font.new("芫荽手寫", "Iansui", "Iansui", SERIF, [ 400 ])
    }.freeze

    LATIN = {
      "none" => Font.new("跟中文字型一樣", nil, nil, "", []),
      "schibsted" => Font.new("Schibsted Grotesk", "Schibsted Grotesk", "Schibsted+Grotesk:wght@400..900", "", []),
      "instrument" => Font.new("Instrument Sans", "Instrument Sans", "Instrument+Sans:wght@400..700", "", []),
      "archivo" => Font.new("Archivo", "Archivo", "Archivo:wght@300..800", "", []),
      "figtree" => Font.new("Figtree", "Figtree", "Figtree:wght@300..800", "", []),
      "bricolage" => Font.new("Bricolage Grotesque", "Bricolage Grotesque", "Bricolage+Grotesque:wght@300..800", "", []),
      "newsreader" => Font.new("Newsreader", "Newsreader", "Newsreader:wght@300..700", "", []),
      "literata" => Font.new("Literata", "Literata", "Literata:wght@300..700", "", [])
    }.freeze

    FIELDS = [
      Field.new(:wall, :color, "牆面（頁面底色）", default: "#e9edeb"),
      Field.new(:panel, :color, "淺色塊", default: "#dde3e0"),
      Field.new(:ink, :color, "文字與反白區塊", default: "#1b2824"),
      Field.new(:accent, :color, "強調色（紅點、連結）", default: "#c8281e"),
      Field.new(:button, :color, "按鈕底色", default: "#1b2824"),
      Field.new(:button_ink, :color, "按鈕文字", default: "#ffffff"),
      Field.new(:heading_font, :select, "標題字型", options: FONTS.transform_values(&:label), default: "noto_sans"),
      Field.new(:heading_weight, :range, "標題粗細", min: 300, max: 900, step: 100, default: 500),
      Field.new(:heading_scale, :range, "標題大小", min: 80, max: 140, step: 5, default: 100, unit: "%"),
      Field.new(:body_font, :select, "內文字型", options: FONTS.transform_values(&:label), default: "noto_sans"),
      Field.new(:latin_font, :select, "英數字型", options: LATIN.transform_values(&:label), default: "none"),
      Field.new(:base_size, :range, "內文大小", min: 14, max: 19, default: 16, unit: "px"),
      Field.new(:frame, :select, "作品邊框", options: { shadow: "無框，牆面陰影", mat: "白色卡紙", wood: "細木框", black: "細黑框" }, default: "shadow"),
      Field.new(:corner, :select, "圓角", options: { "0" => "直角", "4" => "微圓", "12" => "圓角", "24" => "大圓角" }, default: "0"),
      Field.new(:button_shape, :select, "按鈕樣式", options: { solid: "實心", outline: "外框", underline: "底線" }, default: "solid"),
      Field.new(:page_width, :range, "內容最大寬度", min: 1080, max: 1680, step: 40, default: 1400, unit: "px"),
      Field.new(:density, :select, "整體留白", options: { compact: "緊湊", normal: "一般", airy: "寬鬆" }, default: "normal")
    ].freeze

    module_function

    def sanitize(raw)
      raw = raw.is_a?(Hash) ? raw : {}
      FIELDS.to_h { |field| [ field.key, field.coerce(raw[field.key]) ] }
    end

    def schema = FIELDS.map(&:to_schema)

    def to_css(tokens)
      ink, wall, accent = tokens.values_at("ink", "wall", "accent")
      density = { "compact" => 0.75, "normal" => 1, "airy" => 1.35 }.fetch(tokens["density"])
      variables = {
        wall:, ink:, accent:, panel: tokens["panel"],
        "ink-soft": mix(ink, wall, 0.68), "ink-faint": mix(ink, wall, 0.5), line: mix(ink, wall, 0.18), "line-strong": mix(ink, wall, 0.4),
        "wall-light": mix("#ffffff", wall, dark?(wall) ? 0.07 : 0.45), "wall-shade": mix(dark?(wall) ? "#000000" : ink, wall, dark?(wall) ? 0.22 : 0.08),
        shadow: channels(dark?(wall) ? "#000000" : ink).join(" "), "accent-text": contrast(accent, wall) >= 4.5 ? accent : ink,
        "on-ink": readable_on(ink, wall), "on-ink-soft": mix(readable_on(ink, wall), ink, 0.7), "line-on-ink": mix(readable_on(ink, wall), ink, 0.24),
        "on-accent": readable_on(accent, "#ffffff"), **scenery(ink, wall),
        button: tokens["button"], "button-ink": tokens["button_ink"],
        "font-heading": stack(tokens["heading_font"], tokens["latin_font"]), "font-body": stack(tokens["body_font"], tokens["latin_font"]),
        "heading-weight": closest_weight(tokens["heading_font"], tokens["heading_weight"]),
        "heading-scale": tokens["heading_scale"].fdiv(100), "base-size": "#{tokens["base_size"]}px",
        corner: "#{tokens["corner"]}px", "page-width": "#{tokens["page_width"]}px", density:
      }
      ":root{#{variables.map { |name, value| "--#{name}:#{value}" }.join(";")}}\n"
    end

    # 展牆場景裡的地板與家具。深色牆面用更暗的剪影，才不會搶過作品
    def scenery(ink, wall)
      return { floor: mix(ink, wall, 0.3), figure: mix(ink, wall, 0.66), "figure-light": mix(ink, wall, 0.5), "figure-dark": mix(ink, wall, 0.86) } unless dark?(wall)

      { floor: mix(ink, wall, 0.2), figure: mix("#000000", wall, 0.42), "figure-light": mix("#000000", wall, 0.24), "figure-dark": mix("#000000", wall, 0.6) }
    end

    def google_fonts_url(tokens)
      families = [ FONTS.fetch(tokens["heading_font"]).google, FONTS.fetch(tokens["body_font"]).google, LATIN.fetch(tokens["latin_font"]).google ].compact.uniq
      return if families.empty?

      "https://fonts.googleapis.com/css2?#{families.map { |family| "family=#{family}" }.join("&")}&display=swap"
    end

    # 襯線英文字只搭宋體、無襯線只搭黑體，免得內文中英文長得不像同一種字
    def stack(font_key, latin_key)
      font = FONTS.fetch(font_key)
      latin = LATIN.fetch(latin_key)
      same_kind = SERIF_LATIN.include?(latin_key) == (font.fallback == SERIF)
      [ (latin.family if same_kind), font.family ].compact.map { |family| %("#{family}") }.push(font.fallback).join(", ")
    end

    def closest_weight(font_key, weight) = FONTS.fetch(font_key).weights.min_by { |available| (available - weight).abs }

    # 前景色佔 ratio、底色佔其餘。在伺服器算好，舊瀏覽器不支援 color-mix 也沒關係
    def mix(front, back, ratio)
      channels(front).zip(channels(back)).map { |a, b| (a * ratio + b * (1 - ratio)).round.clamp(0, 255) }.then { |rgb| "#%02x%02x%02x" % rgb }
    end

    # 偏好的顏色對比夠就用它，不夠就換黑或白
    def readable_on(background, preferred)
      return preferred if contrast(background, preferred) >= 4.5

      %w[#ffffff #111111].max_by { |candidate| contrast(background, candidate) }
    end

    def contrast(one, two)
      light, dark = [ luminance(one), luminance(two) ].minmax.reverse
      (light + 0.05) / (dark + 0.05)
    end

    def dark?(hex) = luminance(hex) < 0.18

    def luminance(hex)
      red, green, blue = channels(hex).map { |value| (value / 255.0).then { |c| c <= 0.04045 ? c / 12.92 : ((c + 0.055) / 1.055)**2.4 } }
      0.2126 * red + 0.7152 * green + 0.0722 * blue
    end

    def channels(hex) = hex.delete("#").scan(/../).map { |pair| pair.to_i(16) }
  end
end
