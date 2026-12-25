# 示範商店。商品、創作者、顧客與數據全部是虛構的，圖片由程式產生，可以放心刪除。
if Product.exists?
  puts "已經有商品，略過示範資料"
  return
end

module DemoSeeds
  module_function

  IMAGES = Rails.root.join("db/seeds/images")

  def image(name, alt)
    @images ||= {}
    @images[name] ||= File.open(IMAGES.join("#{name}.webp")) { |file| MediaAsset.ingest!(file, alt:) }
  end

  def product(images:, variants:, stock: nil, collections: [], **attributes)
    record = Product.new({ status: "active" }.merge(attributes))
    variants.each_with_index do |row, position|
      row = row.dup
      picture = row.delete(:image)
      row.delete(:stock)
      record.variants.build(row.merge(position:, media_asset: (image(*picture) if picture)))
    end
    record.save!
    images.each_with_index { |(name, alt), position| record.product_images.create!(media_asset: image(name, alt), position:) }
    record.variants.zip(variants).each do |variant, row|
      quantity = row[:stock] || stock
      Inventory::Ledger.receive!(variant, quantity, note: "開帳") if variant.track_inventory? && quantity.to_i.positive?
    end
    collections.each { |collection| collection.collection_products.create!(product: record, position: collection.collection_products.count) }
    record.reload
  end

  # 不限量的複製畫：尺寸 × 裱框，不追蹤庫存
  def print_variants(sku, sizes)
    sizes.flat_map do |width, height, price|
      { "不裱框" => 0, "原木框" => 1200, "黑框" => 1200 }.map.with_index do |(frame, extra), index|
        { option1: "#{width} × #{height} cm", option2: frame, price: price + extra + (width >= 60 && extra.positive? ? 600 : 0), sku: "#{sku}-#{width}#{%w[N W B][index]}",
          track_inventory: false, width_cm: width, height_cm: height }
      end
    end
  end

  def settings
    StoreSetting.current.update!(name: "一面牆", tagline: "原作、複製畫與工作室選品", contact_email: "hello@example.com", contact_phone: "02-2222-0000",
      contact_address: "臺北市中正區示範路 1 號 2 樓", company_name: "一面牆示範商店", seo_description: "原作、複製畫與工作室選品。每件作品都標實際尺寸，頁面上看到的比例就是掛在牆上的比例。")
  end

  def catalog
    originals = Collection.create!(title: "原作", description: "<p>每件只有一件。標示紅點的已經售出，半紅點是有人正在付款。</p>", position: 0)
    prints = Collection.create!(title: "複製畫", description: "<p>以典藏級噴墨輸出在棉質紙上，可以選尺寸與裱框。不限量。</p>", position: 1)
    goods = Collection.create!(title: "選品", description: "<p>把畫用在每天會碰到的東西上。</p>", position: 2)

    oil = { medium: "油彩、畫布", signature_note: "右下角簽名", certificate: true }
    wind = product(title: "風的方向 三", kind: "original", artist_name: "周牧", artwork_year: "2025", medium: "壓克力、畫布", width_cm: 130, height_cm: 130, depth_cm: 4, framing: "繃內框，側邊已上色",
      signature_note: "背面簽名", certificate: true, price_on_request: true, description: "<p>系列的第三件，也是最大的一件。顏料先乾刷再刮開，靠近看有很多層。</p><p>適合掛在至少三公尺寬的牆面。</p>",
      images: [ [ "wind", "橫向的藍綠與橘色筆觸，右上方有一個紅點" ] ], variants: [ { price: 0, sku: "ZM-W3" } ], stock: 1, collections: [ originals ])
    ridge = product(title: "中央山脈，清晨", kind: "original", artist_name: "何小滿", artwork_year: "2026", width_cm: 120, height_cm: 60, depth_cm: 3.5, framing: "未裱框", price_on_request: true,
      description: "<p>在合歡山看了三天日出之後畫的。山的層次一共疊了六次，每次等前一層乾透。</p>", images: [ [ "ridge", "晨霧裡層層疊疊的山，太陽剛升起" ] ], variants: [ { price: 0, sku: "HX-RIDGE" } ], stock: 1, collections: [ originals ], **oil)
    bamboo = product(title: "竹，風停的時候", kind: "original", artist_name: "葉青山", artwork_year: "2024", medium: "水墨、宣紙", width_cm: 34, height_cm: 82, framing: "未裱褙", signature_note: "右下角鈐印", certificate: true,
      description: "<p>一筆一節，沒有補筆。</p>", images: [ [ "bamboo", "三根竹子與零星竹葉，右下角有紅色印章" ] ], variants: [ { price: 24_000, sku: "YQ-BAMBOO" } ], stock: 1, collections: [ originals ])
    market = product(title: "夜市收攤前", kind: "original", artist_name: "林日青", artwork_year: "2025", width_cm: 100, height_cm: 100, depth_cm: 3.5, framing: "未裱框",
      description: "<p>最後一批客人還沒走，老闆已經開始收桌子。畫裡的燈是用手指抹出來的。</p>", images: [ [ "market", "夜晚的攤位與暖黃色的燈泡" ] ], variants: [ { price: 98_000, sku: "LR-MARKET" } ], stock: 1, collections: [ originals ], **oil)
    room = product(title: "黃色椅子", kind: "original", artist_name: "林日青", artwork_year: "2024", width_cm: 53, height_cm: 72.5, depth_cm: 2, framing: "胡桃木框", description: "<p>畫家工作室裡唯一沒有沾到顏料的椅子。</p>",
      images: [ [ "room", "藍色房間裡的一張黃椅子，陽光從窗戶照進來" ] ], variants: [ { price: 42_000, sku: "LR-CHAIR" } ], stock: 1, collections: [ originals ], **oil)
    pomelo = product(title: "桌上的文旦", kind: "original", artist_name: "林日青", artwork_year: "2025", width_cm: 53, height_cm: 41, depth_cm: 2, framing: "未裱框", description: "<p>中秋前一週，鄰居送來三顆。畫完就吃掉了。</p>",
      images: [ [ "pomelo", "桌上三顆黃綠色的文旦與格子布" ] ], variants: [ { price: 28_000, sku: "LR-POMELO" } ], stock: 1, collections: [ originals ], **oil)
    roofs = product(title: "屋頂", kind: "original", artist_name: "何小滿", artwork_year: "2025", width_cm: 72.5, height_cm: 91, depth_cm: 3.5, framing: "未裱框", description: "<p>從五樓陽臺往下看的老社區。</p>",
      images: [ [ "roofs", "層層相疊的紅磚色屋頂" ] ], variants: [ { price: 76_000, sku: "HX-ROOFS" } ], stock: 1, collections: [ originals ], **oil)
    paddy = product(title: "收割前", kind: "original", artist_name: "何小滿", artwork_year: "2026", width_cm: 60, height_cm: 45, depth_cm: 2, framing: "未裱框", description: "<p>池上，十月底。隔天這片田就割完了。</p>",
      images: [ [ "paddy", "黃昏的稻田與一間紅頂小屋" ] ], variants: [ { price: 36_000, sku: "HX-PADDY" } ], stock: 1, collections: [ originals ], **oil)
    harbor = product(title: "基隆外港，傍晚", kind: "original", artist_name: "林日青", artwork_year: "2026", width_cm: 91, height_cm: 72.5, depth_cm: 3.5, framing: "未裱框，可加購細木框",
      description: "<p>在外木山的堤防上畫了四個傍晚，趕在太陽下去前收筆。水面的橘色是最後一天才加上去的。</p>", images: [ [ "harbor", "傍晚的港灣，前景是一艘紅色漁船" ] ],
      variants: [ { price: 88_000, sku: "LR-HARBOR" } ], stock: 1, collections: [ originals ], **oil)

    giclee = { kind: "print", option_names: %w[尺寸 裱框], medium: "典藏級噴墨、棉質紙", signature_note: "" }
    product(title: "桌上的文旦（複製畫）", artist_name: "林日青", artwork_year: "2025", original: pomelo, description: "<p>四邊各留兩公分白邊，方便自己裱框。</p>", images: [ [ "frame-oak", "裝在原木框裡的《桌上的文旦》複製畫" ], [ "pomelo", "桌上三顆黃綠色的文旦與格子布" ] ],
      variants: print_variants("PR-POM", [ [ 40, 31, 1280 ], [ 53, 41, 1980 ], [ 80, 62, 3280 ] ]), collections: [ prints ], **giclee)
    product(title: "黃色椅子（複製畫）", artist_name: "林日青", artwork_year: "2024", original: room, description: "<p>四邊各留兩公分白邊，方便自己裱框。</p>", images: [ [ "frame-walnut", "裝在胡桃木框裡的《黃色椅子》複製畫" ], [ "room", "藍色房間裡的一張黃椅子" ] ],
      variants: print_variants("PR-CHR", [ [ 31, 42, 1280 ], [ 53, 72, 2680 ] ]), collections: [ prints ], **giclee)
    product(title: "屋頂（複製畫）", artist_name: "何小滿", artwork_year: "2025", original: roofs, description: "<p>原作已經售出，複製畫持續供應。</p>", images: [ [ "frame-black", "裝在黑框裡的《屋頂》複製畫" ], [ "roofs", "層層相疊的紅磚色屋頂" ] ],
      variants: print_variants("PR-ROF", [ [ 32, 40, 1280 ], [ 48, 60, 1980 ], [ 72, 90, 3680 ] ]), collections: [ prints ], **giclee)

    product(title: "基隆外港帆布袋", subtitle: "12 安棉帆布", option_names: %w[顏色], description: "<p>A4 文件和一件外套都放得下。提把長度可以上肩。</p><p>寬 37 × 高 40 cm，底寬 9 cm。冷水手洗。</p>",
      images: [ [ "tote-natural", "印有港口畫作的原色帆布袋" ], [ "tote-ink", "印有港口畫作的墨黑帆布袋" ] ],
      variants: [ { option1: "原色", price: 680, sku: "TOTE-N", stock: 24, image: [ "tote-natural", "" ] }, { option1: "墨黑", price: 680, sku: "TOTE-K", stock: 2, image: [ "tote-ink", "" ] } ], collections: [ goods ])
    product(title: "山與夜市馬克杯", subtitle: "350 ml，可微波", option_names: %w[圖案], description: "<p>高溫燒製，圖案不會洗掉。可以放洗碗機。</p>",
      images: [ [ "mug-white", "印有山景的白色馬克杯" ], [ "mug-ink", "印有夜市的深色馬克杯" ] ],
      variants: [ { option1: "山", price: 480, compare_at_price: 560, sku: "MUG-R", stock: 40, image: [ "mug-white", "" ] }, { option1: "夜市", price: 480, compare_at_price: 560, sku: "MUG-M", stock: 0, image: [ "mug-ink", "" ] } ], collections: [ goods ])
    shirts = { "米白" => [ "shirt-white", [ 8, 12, 9, 4 ] ], "墨黑" => [ "shirt-ink", [ 0, 6, 3, 2 ] ], "鼠尾草" => [ "shirt-sage", [ 5, 0, 7, 0 ] ] }
    product(title: "風的方向上衣", subtitle: "240 g 重磅純棉", option_names: %w[顏色 尺寸], description: "<p>寬鬆版型，介於兩個尺寸之間建議選小的。</p><ul><li>S：衣長 66，胸寬 52</li><li>M：衣長 69，胸寬 55</li><li>L：衣長 72，胸寬 58</li><li>XL：衣長 75，胸寬 61</li></ul>",
      images: shirts.map { |color, (name, _)| [ name, "#{color}色上衣，胸前印有畫作" ] },
      variants: shirts.flat_map { |color, (name, stocks)| %w[S M L XL].zip(stocks).map { |size, stock| { option1: color, option2: size, price: 980, sku: "TEE-#{name.split("-").last.first(1).upcase}-#{size}", stock:, image: [ name, "" ] } } }, collections: [ goods ])
    product(title: "六張明信片", subtitle: "350 g 棉紙，一組六張", description: "<p>六件作品各一張，背面可以直接寫字。</p>", images: [ [ "postcards", "六張畫作明信片" ] ], variants: [ { price: 240, sku: "CARD-6", stock: 118 } ], collections: [ goods ])
    product(title: "細木畫框", subtitle: "正面壓克力，附卡紙", option_names: %w[木色 尺寸], description: "<p>適合本店複製畫的尺寸，也可以裝自己的作品。</p>", status: "active", publish_at: 6.days.from_now,
      images: [ [ "frame-oak", "橡木畫框" ], [ "frame-walnut", "胡桃木畫框" ], [ "frame-black", "黑色畫框" ] ],
      variants: { "橡木" => "frame-oak", "胡桃木" => "frame-walnut", "黑色" => "frame-black" }.flat_map { |wood, name| { "A4" => 880, "A3" => 1280 }.map { |size, price| { option1: wood, option2: size, price:, sku: "FRM-#{name.split("-").last.first(1).upcase}-#{size}", stock: 10, image: [ name, "" ] } } }, collections: [ goods ])

    # 上架時間錯開，讓「最新」有先後
    [ wind, bamboo, room, roofs, pomelo, market, paddy, ridge, harbor ].each_with_index { |record, index| record.update!(publish_at: (30 - index * 3).days.ago) }
    { originals:, prints:, goods:, sold: roofs, held: market, asked: ridge }
  end

  def storefront(catalog)
    main = [ [ "原作", "/collections/原作" ], [ "複製畫", "/collections/複製畫" ], [ "選品", "/collections/選品" ], [ "配送與退換", "/pages/shipping", [ [ "配送方式", "/pages/shipping" ], [ "退換貨", "/pages/returns" ] ] ], [ "聯絡我們", "/pages/contact" ] ]
    Menu.find_by!(handle: "main").update!(items: main.map { |label, url, children| { "label" => label, "url" => url, "children" => Array(children).map { |name, path| { "label" => name, "url" => path } } } })

    theme = Theme.live
    draft = theme.draft
    draft["groups"]["footer"][0]["settings"]["about"] = "原作、複製畫與工作室選品。\n作品可以預約看實品。"
    grid = draft["templates"]["home"].find { |section| section["type"] == "product_grid" }
    grid["settings"]["collection"] = catalog[:goods].id
    theme.update!(draft:)
    theme.publish!(user: nil, note: "示範資料")
    %w[salon market].each { |key| Theme.create_from_preset!(key) }
  end

  PEOPLE = %w[陳雅婷 林志明 黃怡君 張家豪 李佩珊 王建宏 吳欣怡 劉冠廷 蔡淑芬 楊承翰].freeze
  SOURCES = [
    [ { "utm_source" => "facebook", "utm_medium" => "paid", "utm_campaign" => "秋季原作" }, 5 ], [ { "referrer" => "www.google.com" }, 6 ],
    [ { "utm_source" => "line", "utm_medium" => "social" }, 3 ], [ { "referrer" => "l.instagram.com" }, 3 ], [ {}, 4 ]
  ].flat_map { |source, weight| [ source ] * weight }.freeze

  # 過去九十天的訂單，讓後台的報表有東西看
  def orders(catalog)
    random = Random.new(20)
    sellable = Variant.joins(:product).where(products: { kind: %w[standard print] }).includes(:product).to_a.reject { |variant| variant.product.publish_at&.future? }
    methods = ShippingMethod.ordered.to_a
    95.times do |index|
      at = (90 * (1 - random.rand**0.8)).days.ago + random.rand(3600)
      lines = sellable.sample(random.rand < 0.75 ? 1 : 2, random:).map { |variant| [ variant, random.rand < 0.85 ? 1 : 2 ] }
      record_order(at:, lines:, method: methods.first, provider: %w[ecpay ecpay newebpay line_pay].sample(random:), person: PEOPLE.sample(random:), source: SOURCES.sample(random:), fulfillment: at < 4.days.ago ? "delivered" : %w[unfulfilled shipped].sample(random:), index:)
    end
    sold = catalog[:sold].variants.first
    Inventory::Ledger.set_on_hand!(sold, 0, note: "示範訂單售出")
    record_order(at: 11.days.ago, lines: [ [ sold, 1 ] ], method: methods.second, provider: "bank_transfer", person: "許文彥", source: { "utm_source" => "facebook", "utm_medium" => "paid", "utm_campaign" => "秋季原作" }, fulfillment: "delivered", index: 900)
  end

  def record_order(at:, lines:, method:, provider:, person:, source:, fulfillment:, index:)
    subtotal = lines.sum { |variant, quantity| variant.price * quantity }
    fee = method.fee_for(subtotal)
    order = Order.create!(
      number: "#{at.strftime("%y%m%d")}-D#{format("%04d", index)}", email: "guest#{index}@example.com", phone: format("0900%06d", index), customer_name: person, city: "臺北市", district: "大安區", postal_code: "106",
      address_line: "示範路 #{index + 1} 號", shipping_method: method, shipping_method_name: method.name, subtotal:, shipping_fee: fee, total: subtotal + fee, payment_status: "paid", paid_at: at + 3.minutes,
      fulfillment_status: fulfillment, shipped_at: (at + 2.days if fulfillment != "unfulfilled"), delivered_at: (at + 4.days if fulfillment == "delivered"),
      tracking_carrier: ("黑貓宅急便" if fulfillment != "unfulfilled"), tracking_number: (format("9%011d", index * 7919) if fulfillment != "unfulfilled"), attribution: source, created_at: at, updated_at: at
    )
    lines.each do |variant, quantity|
      order.order_items.create!(product: variant.product, variant:, media_asset: variant.image, kind: variant.product.kind, title: variant.product.title, variant_title: variant.title, sku: variant.sku, unit_price: variant.price, quantity:, stock_state: "none")
    end
    order.payments.create!(provider:, payment_method: { "ecpay" => "credit", "newebpay" => "credit", "line_pay" => "line_pay", "bank_transfer" => "transfer" }.fetch(provider), status: "paid", merchant_trade_no: "DEMO#{format("%06d", index)}", amount: order.total, paid_at: at + 3.minutes, card_last4: ("2222" if provider.in?(%w[ecpay newebpay])), created_at: at, updated_at: at)
    order.order_events.create!(kind: "placed", message: "顧客送出訂單", created_at: at)
    order.order_events.create!(kind: "paid", message: "收到 #{order.total} 元（示範資料）", created_at: at + 3.minutes)
  end

  # 真的走一次下單流程，讓一件原作處在「保留中」
  def pending_order(catalog)
    bank = PaymentProvider.find_by!(code: "bank_transfer")
    bank.assign_credentials({ "bank_code" => "000", "bank_name" => "示範銀行", "account_number" => "00000000000000", "account_name" => "一面牆示範商店" }, test_mode: false)
    bank.update!(enabled: true, test_mode: false, enabled_methods: %w[transfer])
    ecpay = PaymentProvider.find_by!(code: "ecpay")
    ecpay.assign_credentials(Gateways::Ecpay.public_test_credentials, test_mode: true)
    ecpay.update!(enabled: true, test_mode: true, enabled_methods: ecpay.gateway_class.payment_methods.keys.first(4))

    cart = Cart.create!
    cart.add(catalog[:held].variants.first, 1)
    method = ShippingMethod.find_by!(handles_art: true, requires_address: true)
    form = CheckoutForm.new(customer_name: "吳承恩", email: "wu@example.com", phone: "0900123456", shipping_method_id: method.id, city: "臺中市", district: "西區", address_line: "示範路 88 號", payment_choice: "bank_transfer:transfer", expected_total: cart.subtotal + method.fee, agreed: "1")
    form.source = cart
    order = Orders::Place.call(source: cart, form:)
    Payments::Start.call(order:, choice: PaymentProvider.find_choice("bank_transfer:transfer", amount: order.total, staff: true), base_url: "http://localhost:3000")
  end

  def inquiries(catalog)
    catalog[:asked].inquiries.create!(product_title: catalog[:asked].title, name: "郭小姐", email: "kuo@example.com", phone: "0900000111", message: "想掛在客廳沙發上方，牆寬大約 340 公分。請問價格，以及能不能先到現場看？", created_at: 5.hours.ago)
    catalog[:asked].inquiries.create!(product_title: catalog[:asked].title, name: "Daniel", email: "daniel@example.com", message: "請問可以寄到新加坡嗎？", status: "closed", created_at: 9.days.ago)
  end

  # GA4、Search Console、Meta 的示範數據。數據頁會標示這是示範，連上真的帳號、選好資源後就會清掉
  def metrics
    Integration::CODES.each { |code| Integration.for(code).update!(config: { "demo" => true }) }
    random = Random.new(7)
    days = (0..89).map { |offset| Time.zone.today - 1 - offset }
    wave = ->(date) { 1 + 0.18 * Math.sin(date.yday / 7.0 * 2 * Math::PI) + 0.004 * (90 - (Time.zone.today - date).to_i) }
    MetricDay.store!("ga4", days.map { |date| sessions = (210 * wave.(date) * (0.85 + random.rand * 0.3)).round
      [ date, { sessions:, users: (sessions * 0.82).round, page_views: (sessions * 3.4).round, add_to_carts: (sessions * 0.07).round, checkouts: (sessions * 0.028).round } ] })
    MetricDay.store!("gsc", days.drop(2).map { |date| impressions = (2400 * wave.(date) * (0.85 + random.rand * 0.3)).round
      [ date, { impressions:, clicks: (impressions * (0.028 + random.rand * 0.008)).round, position: (13.5 - random.rand * 2).round(1) } ] })
    MetricDay.store!("meta", days.map { |date| spend = (720 * wave.(date) * (0.8 + random.rand * 0.4)).round; impressions = spend * 11
      [ date, { spend:, impressions:, clicks: (impressions * 0.014).round, purchases: (spend / 900.0 * (0.5 + random.rand)).round, purchase_value: (spend * (1.4 + random.rand * 1.8)).round } ] })
    { 28 => 1.0, 90 => 3.1, 7 => 0.26 }.each do |span, scale|
      MetricSnapshot.store!("ga4", "channels", span, [ [ "Paid Social", 1840, 9 ], [ "Organic Search", 1610, 12 ], [ "Direct", 1120, 7 ], [ "Organic Social", 860, 5 ], [ "Referral", 240, 1 ] ].map { |name, sessions, purchases| { name:, sessions: (sessions * scale).round, purchases: (purchases * scale).round } })
      MetricSnapshot.store!("gsc", "queries", span, [ [ "原作 油畫 購買", 184, 3900, 6.1 ], [ "客廳掛畫 尺寸", 162, 7200, 8.4 ], [ "基隆 油畫", 96, 1100, 3.2 ], [ "複製畫 推薦", 88, 6400, 11.8 ], [ "一面牆 藝廊", 74, 160, 1.1 ], [ "文旦 畫", 41, 690, 5.0 ], [ "掛畫高度", 38, 5200, 14.6 ], [ "水墨 竹 小品", 22, 480, 7.7 ] ].map { |name, clicks, impressions, position| { name:, clicks: (clicks * scale).round, impressions: (impressions * scale).round, position: } })
      MetricSnapshot.store!("gsc", "openings", span, [ [ "複製畫 推薦", 88, 6400, 11.8 ], [ "掛畫高度", 38, 5200, 14.6 ], [ "客廳掛畫 尺寸", 162, 7200, 8.4 ], [ "無框畫 裱框 差別", 9, 2100, 18.3 ], [ "新居 送禮 畫", 6, 1300, 16.9 ] ].map { |name, clicks, impressions, position| { name:, clicks: (clicks * scale).round, impressions: (impressions * scale).round, position: } })
      MetricSnapshot.store!("gsc", "pages", span, [ [ "/collections/原作", 301, 8800, 7.0 ], [ "/", 188, 5400, 5.2 ], [ "/products/基隆外港-傍晚", 97, 1900, 4.8 ], [ "/collections/複製畫", 84, 5100, 12.2 ] ].map { |name, clicks, impressions, position| { name:, clicks: (clicks * scale).round, impressions: (impressions * scale).round, position: } })
      MetricSnapshot.store!("meta", "campaigns", span, [ [ "秋季原作", 11_800, 168_000, 2380, 11, 38_400 ], [ "複製畫常態", 6900, 92_000, 1210, 9, 17_600 ], [ "再行銷：看過沒買", 2400, 21_000, 460, 6, 14_900 ] ].map { |name, spend, impressions, clicks, purchases, value| { name:, spend: (spend * scale).round, impressions: (impressions * scale).round, clicks: (clicks * scale).round, purchases: (purchases * scale).round, purchase_value: (value * scale).round } })
    end
  end

  def run
    settings
    items = catalog
    storefront(items)
    orders(items)
    pending_order(items)
    inquiries(items)
    metrics
    puts "示範商店建立完成：#{Product.count} 件商品、#{Order.count} 張訂單"
  end
end

DemoSeeds.run
