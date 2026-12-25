require "test_helper"

module Storefront
  class PagesTest < ActionDispatch::IntegrationTest
    XSS = %(<img src=x onerror=alert(1)><script>alert(2)</script>"'><svg/onload=alert(3)>).freeze

    test "上架、下架、排程與草稿，前台看到的和後台設定的一樣" do
      products = {
        on: create_product(title: "上架中"), draft: create_product(title: "草稿中", status: "draft"), archived: create_product(title: "封存中", status: "archived"),
        later: create_product(title: "明天上架", publish_at: 1.day.from_now), ended: create_product(title: "昨天下架", publish_at: 3.days.ago, unpublish_at: 1.day.ago)
      }
      visible = lambda do
        products.to_h do |key, product|
          get product_path(product)
          status = response.status
          get sitemap_path
          listed = response.body.include?(product_url(product))
          get search_path, params: { q: product.title }
          assert_equal listed, css_select(".card__link").any?, key.to_s
          [ key, status == 200 && listed ]
        end
      end
      assert_equal({ on: true, draft: false, archived: false, later: false, ended: false }, visible.call)
      travel(2.days) { assert_equal({ on: true, draft: false, archived: false, later: true, ended: false }, visible.call) }
    end

    test "草稿只有後台的人看得到，而且不給搜尋引擎" do
      draft = create_product(title: "草稿", status: "draft")
      get product_path(draft)
      assert_response :not_found
      sign_in(role: "editor")
      get product_path(draft)
      assert_response :ok
      assert_select ".staff-banner", /沒有上架/
      assert_select "meta[name=robots][content=noindex]"
    end

    test "商品、選單、搜尋字裡的程式碼不會執行" do
      product = create_product(title: "帆布#{XSS}".first(120), subtitle: XSS.first(120), description: "<p>說明</p>#{XSS}<a href='javascript:alert(4)'>連結</a><iframe src='//evil.example'></iframe>")
      assert_no_match(/script|onerror|svg|iframe|javascript/, product.description, "存進資料庫前就要過濾")
      StoreSetting.current.update!(name: "店<b>名", tagline: XSS)
      get product_path(product)
      assert_clean_html
      assert_select ".rich p", "說明"
      assert_select "a[href^=javascript]", 0
      data = css_select("script[type='application/ld+json']").map { |node| JSON.parse(node.text) }
      assert_includes data.pluck("name"), product.title

      get search_path, params: { q: XSS }
      assert_clean_html
      get order_lookup_path, params: { number: XSS }
      assert_clean_html
      post product_inquiries_path(product), params: { inquiry: { name: XSS, email: XSS, message: XSS } }
      assert_clean_html
    end

    test "奇怪的參數不會讓頁面出錯" do
      product = create_shirt
      collection = Collection.create!(title: "全部衣服", published: true)
      [
        search_path(q: "%_\\'\"", page: "-1"), search_path(q: { a: 1 }), search_path(q: "長" * 5000), collection_path("all", page: "99999999999999999999", sort: "x'; DROP TABLE", kind: [ "a" ]),
        collection_path(collection, in_stock: "x"), product_path(product, theme_preview: "1 OR 1=1"), "/collections/#{ERB::Util.url_encode("沒有這個")}", "/pages/nope", "/cart?x[]=1", "/orders/lookup?number[]=1"
      ].each do |path|
        get path
        assert_includes [ 200, 404 ], response.status, path
      end
      [ "/search?q=%FF%FE", "/products/%FF" ].each do |path|
        get path
        assert_includes [ 400, 404 ], response.status, path
      end
    end

    test "找不到的網址用商店自己的版面，掃描程式只拿到靜態頁" do
      get "/nothing/here"
      assert_response :not_found
      assert_select "h1", /空的/
      [ "/wp-login.php", "/.env", "/.git/config", "/admin/nothing", "/rails/active_storage/blobs/redirect/x/y.png" ].each do |path|
        get path
        assert_response :not_found
        assert_select ".site-header", 0, path
      end
    end

    test "安全標頭：不允許行內程式與內嵌，也不透露伺服器資訊" do
      get root_path
      policy = response.headers["Content-Security-Policy"]
      assert_no_match(/unsafe-inline|unsafe-eval|\*(?!\.)/, policy)
      [ "default-src 'self'", "object-src 'none'", "base-uri 'self'", "frame-ancestors 'self'", "form-action 'self' https://*.ecpay.com.tw https://*.newebpay.com" ].each { |rule| assert_includes policy, rule }
      assert_equal "nosniff", response.headers["X-Content-Type-Options"]
      assert_nil response.headers["X-Runtime"]
      assert_select "[style], [onclick], [onload]", 0
    end

    test "填了追蹤碼才放寬政策，訂單與報價頁不載入，管理者自己逛也不算" do
      create_product
      StoreSetting.current.update!(ga4_measurement_id: "G-ABC123DEF4", meta_pixel_id: "123456789012345")
      get root_path
      assert_match "googletagmanager.com", response.headers["Content-Security-Policy"]
      assert_select "script#tracking", 1
      order = place_order(Variant.first)
      get order_access_path(token: order.access_token)
      quote = Quote.create!(variant: Variant.first, price: 100, expires_at: 1.day.from_now)
      get quote_path(token: quote.token)
      assert_no_match(/googletagmanager|facebook/, response.headers["Content-Security-Policy"])
      assert_select "script#tracking", 0

      sign_in
      get root_path
      assert_select "script#tracking", 0
    end

    test "關店時客人只看到公告，管理者照常" do
      StoreSetting.current.update!(open: false, closed_message: "搬家中")
      create_product
      get root_path
      assert_response :service_unavailable
      assert_select "body", /搬家中/
      assert_no_difference("CartItem.count") { post cart_items_path, params: { product: Product.last.slug } }
      get robots_path
      assert_match(/^Disallow: \/$/, response.body)
      sign_in(role: "editor")
      get root_path
      assert_response :ok
    end

    test "每套版型的每種頁面都打得開" do
      create_original
      print = create_product(title: "複製畫", kind: "print", height_cm: 40, width_cm: 50)
      shirt = create_shirt
      collection = Collection.create!(title: "系列", published: true, products: [ print, shirt ])
      page = Page.create!(title: "關於", body: "<p>你好</p>", published: true)
      ThemeKit::Presets.all.each do |preset|
        Theme.create_from_preset!(preset.key, name: preset.name).activate!
        [ root_path, product_path(Product.find_by(kind: "original")), product_path(print), product_path(shirt), collection_path(collection), collection_path("all"), page_path(page), theme_stylesheet_path ].each do |path|
          get path
          assert_response :ok, "#{preset.name} #{path}"
        end
        assert_equal "text/css", response.media_type
      end
    end

    private
      def assert_clean_html
        document = Nokogiri::HTML5(response.body)
        assert_empty document.xpath("//@*[starts-with(name(), 'on')]").map(&:to_s)
        assert_empty document.css("script:not([src])").reject { |node| node["type"].in?(%w[application/ld+json application/json importmap module]) }.map(&:to_s)
        assert_empty document.css("img[src=x], svg[onload], iframe").map(&:to_s)
      end
  end
end
