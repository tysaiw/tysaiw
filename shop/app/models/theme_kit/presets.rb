module ThemeKit
  # 三套起始版型。內容可以直接用，也可以當成範本改
  module Presets
    Preset = Data.define(:key, :name, :summary, :tokens, :home)

    module_function

    def all = [ plaster, salon, market ]
    def find(key) = all.find { |preset| preset.key == key }

    def document(key)
      preset = find(key)
      Document.sanitize(
        "tokens" => preset.tokens,
        "groups" => {
          "header" => [ { "type" => "header", "settings" => { "layout" => key == "salon" ? "center" : "left" } } ],
          "footer" => [ { "type" => "footer", "settings" => { "tone" => key == "salon" ? "panel" : "ink" } } ]
        },
        "templates" => {
          "home" => preset.home,
          "product" => [ { "type" => "main_product" }, { "type" => "related_products" } ],
          "artwork" => [ { "type" => "main_artwork" }, { "type" => "room_view" }, { "type" => "related_products", "settings" => { "source" => "artist", "heading" => "同一位創作者", "ratio" => "natural" } } ],
          "collection" => [ { "type" => "main_collection" } ],
          "page" => [ { "type" => "main_page" } ]
        }
      )
    end

    def plaster
      Preset.new(
        key: "plaster", name: "白牆", summary: "展場的冷白牆面，作品照實際比例掛著。適合以畫作為主的店。",
        tokens: { "wall" => "#e7ebe9", "panel" => "#d8dfdc", "ink" => "#17231f", "accent" => "#cf2a1d", "button" => "#17231f", "button_ink" => "#ffffff",
          "heading_font" => "noto_sans", "heading_weight" => 500, "body_font" => "noto_sans", "latin_font" => "schibsted", "frame" => "shadow", "corner" => "0" },
        home: [
          section("wall_hero", heading: "把原作掛回家", text: "原作、複製畫與工作室選品。每件作品都標實際尺寸，頁面上的大小比例就是掛在牆上的比例。", button_label: "看所有作品", button_link: "/collections", side: "right", height: "l"),
          section("art_wall", heading: "牆上的作品", text: "左右捲動。長椅高 45 公分，可以拿來對照作品大小。", limit: 8, figure: "bench"),
          section("product_grid", heading: "選品", limit: 4, columns: 4, tone: "panel"),
          section("faq", heading: "買作品之前", blocks: shipping_questions),
          section("contact", heading: "想看實品", text: "作品可以預約現場看。先告訴我們想看哪一件，方便準備。")
        ]
      )
    end

    def salon
      Preset.new(
        key: "salon", name: "暗室", summary: "深色牆面、宋體標題，畫作會從牆上跳出來。適合油畫與大尺寸作品。",
        tokens: { "wall" => "#1c3037", "panel" => "#27414a", "ink" => "#efe7d6", "accent" => "#e4573d", "button" => "#efe7d6", "button_ink" => "#1c3037",
          "heading_font" => "chiron_sung", "heading_weight" => 500, "heading_scale" => 110, "body_font" => "noto_sans", "latin_font" => "newsreader", "frame" => "wood", "corner" => "0", "density" => "airy" },
        home: [
          section("wall_hero", heading: "今天牆上是這一件", text: "每次只介紹一件作品。看完再往下走。", button_label: "進展間", button_link: "/collections", side: "left", height: "full", direction: "vertical"),
          section("quote", text: "畫的大小會決定你要站多遠。\n所以我們把每一件都照比例掛出來。", source: "展間說明", tone: "panel"),
          section("art_wall", heading: "展間", limit: 10, figure: "person", gap: 45),
          section("product_grid", heading: "複製畫與選品", limit: 4, columns: 4),
          section("faq", heading: "買作品之前", blocks: shipping_questions, tone: "panel")
        ]
      )
    end

    def market
      Preset.new(
        key: "market", name: "市集", summary: "明亮、圓角、商品優先。適合規格品多、更新快的店。",
        tokens: { "wall" => "#ffffff", "panel" => "#e6ecff", "ink" => "#1b2150", "accent" => "#f2542d", "button" => "#2a45e0", "button_ink" => "#ffffff",
          "heading_font" => "chiron_round", "heading_weight" => 700, "heading_scale" => 105, "body_font" => "chiron_round", "latin_font" => "figtree", "frame" => "mat", "corner" => "12", "density" => "compact" },
        home: [
          section("product_grid", heading: "這週新上架", limit: 8, columns: 4, ratio: "square"),
          section("collection_list", heading: "照系列逛", columns: 3, tone: "panel"),
          section("art_wall", heading: "也有畫", text: "依實際尺寸比例掛出來，左右捲動看看。", limit: 8),
          section("image_text", heading: "關於這間店", body: "<p>在這裡寫下你們怎麼挑東西、東西從哪裡來。兩三句就夠。</p>", button_label: "聯絡我們", button_link: "/pages/contact"),
          section("faq", heading: "常見問題", blocks: shipping_questions)
        ]
      )
    end

    def section(type, tone: "wall", blocks: nil, **settings)
      { "type" => type, "settings" => settings.merge(tone:).transform_keys(&:to_s), "blocks" => blocks }.compact
    end

    def shipping_questions
      [
        [ "作品怎麼寄？", "原作由專人配送，出貨前會拍照並約時間。複製畫捲筒寄送，選框的話會平放裝箱。" ],
        [ "原作有保證書嗎？", "有附保證書的作品會寫在作品資料裡，隨作品一起寄出。" ],
        [ "可以退貨嗎？", "收到後七天內可以退。請保留原包裝，先跟我們聯絡再寄回。依客人指定尺寸或裱框製作的商品除外。" ],
        [ "可以刷卡分期嗎？", "結帳時會列出目前可用的付款方式。高單價作品建議用銀行匯款，也可以先詢問。" ]
      ].map { |question, answer| { "type" => "item", "settings" => { "question" => question, "answer" => "<p>#{answer}</p>" } } }
    end
  end
end
