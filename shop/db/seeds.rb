# 基本資料。重複執行是安全的：只補上缺少的，不會蓋掉改過的內容。
# 示範商品與訂單只在開發環境，或指定 DEMO=1 時才會建立。

StoreSetting.current
PaymentProvider.ensure_all!
Menu.ensure_all!
Integration::CODES.each { |code| Integration.for(code) }

{ "terms" => "購物條款", "privacy" => "隱私權政策", "shipping" => "配送方式", "returns" => "退換貨", "contact" => "聯絡我們" }.each do |slug, title|
  Page.create_with(title:, published: true, body: Rails.root.join("db/seeds/pages/#{slug}.html").read).find_or_create_by!(slug:)
end

if ShippingMethod.none?
  ShippingMethod.create!(name: "宅配", description: "付款後三個工作天內寄出", fee: 120, free_over: 3000, position: 0)
  ShippingMethod.create!(name: "作品專車配送", description: "專人送到府並協助檢查，出貨前會先約時間", fee: 1500, handles_art: true, position: 1)
  ShippingMethod.create!(name: "自取", description: "準備好之後寄信通知", fee: 0, handles_art: true, requires_address: false, position: 2)
end

{
  "main" => [ [ "所有作品", "/collections/all" ], [ "聯絡我們", "/pages/contact" ] ],
  "footer" => [ [ "所有作品", "/collections/all" ], [ "訂單查詢", "/orders/lookup" ], [ "聯絡我們", "/pages/contact" ] ],
  "policies" => [ [ "購物條款", "/pages/terms" ], [ "隱私權政策", "/pages/privacy" ], [ "配送方式", "/pages/shipping" ], [ "退換貨", "/pages/returns" ] ]
}.each do |handle, links|
  menu = Menu.find_by!(handle:)
  menu.update!(items: links.map { |label, url| { "label" => label, "url" => url } }) if menu.items.empty?
end

Theme.create_from_preset!("plaster").activate! if Theme.none?

load Rails.root.join("db/seeds/demo.rb") if ENV["DEMO"] == "1" || (Rails.env.development? && ENV["DEMO"] != "0")
