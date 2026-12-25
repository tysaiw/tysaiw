require "test_helper"

class SanitizingTest < ActiveSupport::TestCase
  test "編輯器內容只留下排版" do
    dirty = <<~HTML
      <h2 onclick="x()" style="color:red" class="a">標題</h2><script>alert(1)</script><style>*{display:none}</style>
      <a href="javascript:alert(1)">一</a><a href=" JaVaScRiPt:alert(1)">二</a><a href="data:text/html,x">三</a><a href="//evil.example">四</a>
      <a href="https://example.com/a?b=1" target="_blank">五</a><a href="/products/x">六</a><a href="mailto:a@example.com">七</a>
      <img src="https://evil.example/pixel.gif"><img src="/media/abcdefgh12345678/large" alt="圖" onerror="x()">
      <iframe src="/admin"></iframe><form action="/admin"><input></form><math><mi xlink:href="data:x"></mi></math><svg><script>alert(1)</script></svg>
    HTML
    clean = RichText.sanitize(dirty)
    assert_no_match(/script|onclick|onerror|style|iframe|form|input|svg|math|evil|javascript|data:|class=/i, clean)
    fragment = Nokogiri::HTML5.fragment(clean)
    assert_equal [ nil, nil, nil, nil, "https://example.com/a?b=1", "/products/x", "mailto:a@example.com" ], fragment.css("a").pluck("href")
    assert_equal [ "/media/abcdefgh12345678/large" ], fragment.css("img").pluck("src")
    assert_equal clean, RichText.sanitize(clean), "再過濾一次結果不變"
  end

  test "連結只接受網頁、信箱、電話與站內路徑" do
    [ "https://example.com", "http://example.com/a b", "/products/海", "#faq", "mailto:a@example.com", "tel:+886-2-2345-6789" ].each { |url| assert SafeUrl.valid?(url.tr(" ", "")), url }
    [ "", "javascript:alert(1)", "JAVASCRIPT:alert(1)", "java\nscript:alert(1)", "\u0001javascript:alert(1)", "data:text/html,x", "vbscript:x", "//evil.example", "/\\evil.example", "\\\\evil.example", "ftp://a", "https://", "example.com" ].each do |url|
      assert_not SafeUrl.valid?(url), url.inspect
    end
  end

  test "選單只存乾淨的連結" do
    menu = Menu.create!(handle: "main", title: "主選單", items: [
      { "label" => "壞的", "url" => "javascript:alert(1)" }, { "label" => "", "url" => "/a" },
      { "label" => "好的", "url" => "/collections/all", "children" => [ { "label" => "下層", "url" => "/pages/about", "children" => [ { "label" => "太深", "url" => "/x" } ] } ] }
    ])
    assert_equal [ { "label" => "好的", "url" => "/collections/all", "children" => [ { "label" => "下層", "url" => "/pages/about", "children" => [] } ] } ], menu.items
  end

  test "金流紀錄不留卡號、帳號與個資" do
    payload = PaymentEvent.mask("card6no" => "431195", "card4no" => "2222", "vAccount" => "9103522175887271", "CheckMacValue" => "A" * 64, "Email" => "a@example.com",
      "RtnCode" => "1", "Result" => { "PayBankCode" => "812", "PayerAccount5Code" => "12345", "MaskedCreditCardNumber" => "****1234" }, "long" => "x" * 9000)
    assert_no_match(/431195|2222|9103522|AAAA|example\.com|12345|1234/, payload.to_json)
    assert_equal "1", payload["RtnCode"]
    assert_operator payload["long"].length, :<=, 300
  end

  test "顧客資料在資料庫裡是加密的" do
    order = place_order(create_product.variants.first)
    raw = Order.connection.select_one("SELECT * FROM orders WHERE id = #{order.id}").to_json
    [ order.email, order.phone, order.customer_name, order.address_line ].each { |value| assert_not_includes raw, value }
    assert_equal order, Order.search(order.email.upcase).first
    enable_provider("ecpay")
    assert_not_includes PaymentProvider.connection.select_value("SELECT credentials FROM payment_providers WHERE code = 'ecpay'"), Factories::ECPAY["hash_key"]
  end
end
