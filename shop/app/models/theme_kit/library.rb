module ThemeKit
  # 所有區塊的宣告
  module Library
    module_function

    def sections = @sections ||= build.freeze
    def for_template(template) = sections.values.select { |type| type.allowed_on?(template) }

    def build
      list = {}
      add = ->(key, label, **options, &definition) { list[key.to_s] = SectionType.new(key, label, **options, &definition) }
      anywhere = %w[home product artwork collection page]
      ratios = { natural: "依原圖比例", square: "正方形", portrait: "直式 4:5", landscape: "橫式 4:3" }

      # ── 頁首與頁尾 ──────────────────────────────
      add.call(:announcement, "公告列", on: [], styled: false, required: true) do
        field :text, :text, "文字", default: "", max_length: 80, hint: "留空就不顯示"
        field :link, :link, "連結"
      end

      add.call(:header, "頁首", on: [], styled: false, required: true) do
        field :logo, :image, "標誌圖片", hint: "沒有圖片時顯示店名"
        field :logo_height, :range, "標誌高度", min: 20, max: 80, step: 2, default: 32, unit: "px"
        field :layout, :select, "排列", options: { left: "標誌靠左", center: "標誌置中" }, default: "left"
        field :menu, :menu, "選單", default: "main"
        field :show_search, :toggle, "顯示搜尋", default: true
        field :sticky, :toggle, "捲動時固定在上方", default: true
      end

      add.call(:footer, "頁尾", on: [], styled: false, required: true) do
        field :about, :textarea, "簡介", max_length: 300
        field :menu_a, :menu, "第一組選單", default: "footer"
        field :menu_b, :menu, "第二組選單", default: "policies"
        field :line, :link, "LINE 官方帳號網址"
        field :instagram, :link, "Instagram 網址"
        field :facebook, :link, "Facebook 網址"
        field :threads, :link, "Threads 網址"
        field :youtube, :link, "YouTube 網址"
        field :show_contact, :toggle, "顯示聯絡資訊", default: true
        field :tone, :select, "底色", options: { panel: "淺色塊", wall: "牆面", ink: "反白", accent: "強調色" }, default: "ink"
      end

      # ── 自由區塊 ────────────────────────────────
      add.call(:wall_hero, "開場牆面", on: anywhere, limit: 2, summary: "把一件作品掛在牆上，旁邊是展牌") do
        field :heading, :text, "標題", max_length: 60
        field :text, :textarea, "說明", max_length: 240
        field :product, :product, "作品", hint: "沒選就用最新上架的作品"
        field :button_label, :text, "按鈕文字", max_length: 20
        field :button_link, :link, "按鈕連結"
        field :side, :select, "作品位置", options: { right: "右邊", left: "左邊" }, default: "right"
        field :direction, :select, "標題方向", options: { horizontal: "橫排", vertical: "直排" }, default: "horizontal", hint: "手機一律橫排"
        field :height, :select, "高度", options: { m: "中", l: "大", full: "滿版" }, default: "l"
      end

      add.call(:hero, "滿版圖片", on: anywhere, limit: 4, summary: "大圖加標題與按鈕", starter: { settings: { heading: "在這裡寫標題" } }) do
        field :image, :image, "圖片"
        field :heading, :text, "標題", max_length: 60
        field :text, :textarea, "說明", max_length: 240
        field :button_label, :text, "按鈕文字", max_length: 20
        field :button_link, :link, "按鈕連結"
        field :second_label, :text, "第二個按鈕文字", max_length: 20
        field :second_link, :link, "第二個按鈕連結"
        field :position, :select, "文字位置", options: { bottom_left: "左下", middle_left: "左側置中", center: "正中央", bottom_right: "右下" }, default: "bottom_left"
        field :height, :select, "高度", options: { s: "小", m: "中", l: "大", full: "滿版" }, default: "l"
        field :shade, :range, "圖片壓暗", min: 0, max: 70, step: 5, default: 25, unit: "%"
        field :text_color, :select, "文字顏色", options: { light: "淺色", dark: "深色" }, default: "light"
      end

      add.call(:art_wall, "展牆", on: anywhere, limit: 4, summary: "依實際尺寸比例把作品掛成一面牆，可左右捲動") do
        field :heading, :text, "標題", max_length: 60
        field :text, :textarea, "說明", max_length: 240
        field :collection, :collection, "系列", hint: "沒選就用最新的作品"
        field :limit, :range, "最多幾件", min: 3, max: 16, default: 8
        field :gap, :range, "作品間距", min: 15, max: 80, step: 5, default: 35, unit: "cm"
        field :figure, :select, "比例參考", options: { bench: "長椅", person: "站著的人", none: "不顯示" }, default: "bench"
      end

      add.call(:product_grid, "商品格", on: anywhere, summary: "從系列挑商品排成格狀") do
        field :heading, :text, "標題", max_length: 60
        field :text, :textarea, "說明", max_length: 240
        field :collection, :collection, "系列", hint: "沒選就用最新上架的商品"
        field :limit, :range, "最多幾件", min: 2, max: 24, default: 8
        field :columns, :range, "每列幾件", min: 2, max: 5, default: 4
        field :ratio, :select, "圖片比例", options: ratios, default: "portrait"
        field :link_label, :text, "看全部的文字", default: "看全部", max_length: 20
      end

      add.call(:collection_list, "系列入口", on: anywhere, block_limit: 8, summary: "幾個系列並排，點進去看全部") do
        field :heading, :text, "標題", max_length: 60
        field :columns, :range, "每列幾個", min: 2, max: 4, default: 3
        field :ratio, :select, "圖片比例", options: ratios, default: "landscape"
        block :collection, "系列", limit: 8 do
          field :collection, :collection, "系列"
          field :title, :text, "自訂名稱", hint: "留空就用系列名稱", max_length: 40
          field :image, :image, "自訂圖片"
        end
      end

      add.call(:image_text, "圖文並排", on: anywhere, summary: "一張圖配一段文字", starter: { settings: { heading: "在這裡寫標題", body: "<p>在這裡寫內容。</p>" } }) do
        field :image, :image, "圖片"
        field :heading, :text, "標題", max_length: 60
        field :body, :richtext, "內文"
        field :button_label, :text, "按鈕文字", max_length: 20
        field :button_link, :link, "按鈕連結"
        field :side, :select, "圖片位置", options: { left: "左邊", right: "右邊" }, default: "left"
        field :image_width, :range, "圖片寬度", min: 35, max: 65, step: 5, default: 50, unit: "%"
      end

      add.call(:rich_text, "文字", on: anywhere, summary: "標題加一段內文", starter: { settings: { heading: "在這裡寫標題", body: "<p>在這裡寫內容。</p>" } }) do
        field :heading, :text, "標題", max_length: 60
        field :body, :richtext, "內文"
        field :align, :select, "對齊", options: { left: "靠左", center: "置中" }, default: "left"
        field :width, :select, "寬度", options: { narrow: "窄", normal: "一般", wide: "寬" }, default: "normal"
      end

      add.call(:gallery, "圖片集", on: anywhere, block_limit: 20, summary: "多張圖片並排，可以加圖說", starter: { blocks: [ { type: "image" }, { type: "image" }, { type: "image" } ] }) do
        field :heading, :text, "標題", max_length: 60
        field :layout, :select, "排法", options: { row: "同高並排", grid: "格狀" }, default: "row"
        field :row_height, :select, "圖片大小", options: { s: "小", m: "中", l: "大" }, default: "m"
        block :image, "圖片", limit: 20 do
          field :image, :image, "圖片"
          field :caption, :text, "圖說", max_length: 80
          field :link, :link, "連結"
        end
      end

      add.call(:quote, "引言", on: anywhere, summary: "放大的一段話", starter: { settings: { text: "在這裡寫一句話" } }) do
        field :text, :textarea, "內容", max_length: 300
        field :source, :text, "出處", max_length: 80
      end

      add.call(:faq, "問與答", on: anywhere, block_limit: 20, summary: "點開才看得到回答", starter: { settings: { heading: "常見問題" }, blocks: [ { type: "item", settings: { question: "在這裡寫問題", answer: "<p>在這裡寫回答。</p>" } } ] }) do
        field :heading, :text, "標題", max_length: 60
        block :item, "問題", limit: 20 do
          field :question, :text, "問題", max_length: 120
          field :answer, :richtext, "回答"
        end
      end

      add.call(:contact, "聯絡資訊", on: anywhere, limit: 2, summary: "顯示商店設定裡的電話、信箱與地址") do
        field :heading, :text, "標題", default: "聯絡我們", max_length: 60
        field :text, :textarea, "說明", max_length: 240
        field :map_link, :link, "地圖連結"
        field :line, :link, "LINE 官方帳號網址"
      end

      add.call(:divider, "分隔", on: anywhere, summary: "一條線或一段留白") do
        field :line, :toggle, "顯示線條", default: true
      end

      # ── 各頁面的主體 ────────────────────────────
      buying_blocks = lambda do |type|
        type.block(:title, "名稱", limit: 1)
        type.block(:buy, "價格與購買", limit: 1)
        type.block(:details, "規格／作品資料", limit: 1)
        type.block(:description, "商品說明", limit: 1)
        type.block(:text, "自訂文字", limit: 4) do
          field :heading, :text, "標題", max_length: 40
          field :body, :richtext, "內文"
          field :collapsed, :toggle, "預設收合", default: false
        end
      end

      add.call(:main_product, "商品主體", on: "product", limit: 1, required: true, block_limit: 8) do
        field :gallery, :select, "圖片排法", options: { stack: "直向排列", grid: "兩欄並排", strip: "橫向滑動" }, default: "stack"
        field :ratio, :select, "圖片比例", options: ratios, default: "natural"
        field :image_width, :range, "圖片區寬度", min: 45, max: 70, step: 5, default: 60, unit: "%"
        buying_blocks.call(self)
      end

      add.call(:main_artwork, "作品主體", on: "artwork", limit: 1, required: true, block_limit: 8) do
        field :stage, :select, "作品呈現", options: { wall: "掛在牆面上", plain: "只放圖片" }, default: "wall"
        field :image_width, :range, "作品區寬度", min: 45, max: 75, step: 5, default: 65, unit: "%"
        buying_blocks.call(self)
      end

      add.call(:room_view, "空間示意", on: "artwork", limit: 1, summary: "把作品依實際尺寸放進房間") do
        field :heading, :text, "標題", default: "掛起來的大小", max_length: 60
        field :furniture, :select, "家具", options: { sofa: "三人沙發", bench: "長椅", console: "玄關桌" }, default: "sofa"
        field :person, :toggle, "加一個 165 公分的人", default: false
      end

      add.call(:related_products, "相關商品", on: %w[product artwork], limit: 2, summary: "同系列或同一位創作者的其他作品") do
        field :heading, :text, "標題", default: "也可以看看", max_length: 60
        field :source, :select, "挑選方式", options: { collection: "同系列", artist: "同一位創作者", newest: "最新上架" }, default: "collection"
        field :limit, :range, "最多幾件", min: 2, max: 8, default: 4
        field :ratio, :select, "圖片比例", options: ratios, default: "portrait"
      end

      add.call(:main_collection, "系列主體", on: "collection", limit: 1, required: true) do
        field :columns, :range, "每列幾件", min: 2, max: 5, default: 4
        field :ratio, :select, "圖片比例", options: ratios, default: "portrait"
        field :per_page, :select, "每頁幾件", options: { "12" => "12", "24" => "24", "48" => "48" }, default: "24"
        field :show_filter, :toggle, "顯示篩選", default: true
        field :show_sort, :toggle, "顯示排序", default: true
      end

      add.call(:main_page, "頁面內文", on: "page", limit: 1, required: true) do
        field :width, :select, "寬度", options: { narrow: "窄", normal: "一般", wide: "寬" }, default: "normal"
      end

      list
    end
  end
end
