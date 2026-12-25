require "test_helper"

module Storefront
  class CheckoutTest < ActionDispatch::IntegrationTest
    setup do
      @shirt = create_shirt(stock: 3)
      @method = shipping_method
      enable_provider("ecpay")
    end

    test "從商品頁買到付款頁，再從導回看到訂單" do
      get product_path(@shirt)
      assert_response :ok
      add_to_cart(@shirt, options: %w[S 白], quantity: 2)
      assert_redirected_to cart_path
      get checkout_path
      assert_select "input[name='checkout_form[expected_total]'][value='2700']"

      assert_difference "Order.count" => 1 do
        submit_checkout(expected_total: 2700)
      end
      assert_response :ok
      order = Order.last
      assert_select "form[action*='AioCheckOut'] input[name=TotalAmount][value='2700']"
      assert_equal [ 2700, "0912345678", "100", "pending" ], [ order.total, order.phone, order.postal_code, order.payment_status ]
      assert_equal [ 3, 2 ], variant("S", "白").then { |v| [ v.on_hand, v.reserved ] }
      assert_equal "no-store", response.headers["Cache-Control"]

      get order_path(order)
      assert_response :ok
      get cart_path
      assert_select ".cart-line", 0
    end

    test "訂單頁只在剛付完款那一次載入追蹤程式" do
      StoreSetting.current.update!(ga4_measurement_id: "G-ABC123DEF4", meta_pixel_id: "1234567890123")
      add_to_cart(@shirt, options: %w[S 白])
      submit_checkout(expected_total: 1400)
      order = Order.last
      Payments::Apply.call(order.payments.last, Gateways::Result.new(outcome: :paid, merchant_trade_no: order.payments.last.merchant_trade_no, amount: 1400))
      order.update_columns(test: false)

      get order_path(order, paid: 1)
      event = JSON.parse(css_select("#tracking").text)["event"]
      assert_equal [ "purchase", 1400, order.number ], event.values_at("name", "value", "transaction_id")
      assert_no_match(/#{order.email}|#{order.phone}/, event.to_json)

      get order_path(order)
      assert_select "#tracking", 0
      assert_no_match(/googletagmanager|facebook/, response.headers["Content-Security-Policy"])
    end

    test "竄改金額、改掉價格或賣完，都不會用舊資料成立訂單" do
      add_to_cart(@shirt, options: %w[S 藍])
      assert_no_difference("Order.count") { submit_checkout(expected_total: 1) }
      assert_response :unprocessable_content
      assert_select "[role=alert]", /金額/
      assert_select "input[name='checkout_form[expected_total]'][value='1300']"

      variant("S", "藍").update!(price: 1500)
      assert_no_difference("Order.count") { submit_checkout(expected_total: 1300) }
      assert_select "input[name='checkout_form[expected_total]'][value='1600']"

      Inventory::Ledger.set_on_hand!(variant("S", "藍"), 0)
      assert_no_difference("Order.count") { submit_checkout(expected_total: 1600) }
      assert_redirected_to cart_path
    end

    test "買不到草稿、還沒上架、只能詢價或不存在的商品" do
      draft = create_product(title: "草稿", status: "draft")
      later = create_product(title: "之後", publish_at: 1.day.from_now)
      quoted = create_original(title: "洽詢", price: 0, price_on_request: true)
      [ draft.slug, later.slug, "nothing" ].each do |slug|
        post cart_items_path, params: { product: slug }
        assert_response :not_found
      end
      post cart_items_path, params: { product: quoted.slug }
      assert_redirected_to product_path(quoted)
      assert_match(/詢價/, flash[:alert])
      post cart_items_path, params: { product: @shirt.slug, options: { "0" => "S", "1" => "沒有這個顏色" } }
      assert_match(/規格/, flash[:alert])
      assert_equal 0, CartItem.count
    end

    test "數量不能是負的，也不能超過庫存" do
      add_to_cart(@shirt, options: %w[S 藍], quantity: -5)
      add_to_cart(@shirt, options: %w[S 藍], quantity: 99)
      item = CartItem.last
      assert_equal 3, item.quantity
      patch cart_item_path(item), params: { quantity: 500 }
      assert_equal 3, item.reload.quantity
      patch cart_item_path(item), params: { quantity: -1 }
      assert_equal 0, CartItem.count
    end

    test "動不到別人的購物車" do
      add_to_cart(@shirt, options: %w[S 藍])
      item = CartItem.last
      open_session do |stranger|
        stranger.delete cart_item_path(item)
        stranger.assert_response :not_found
        stranger.cookies["cart_id"] = item.cart_id.to_s
        stranger.delete cart_item_path(item)
        stranger.assert_response :not_found
      end
      assert CartItem.exists?(item.id)
    end

    test "填錯的欄位會說明，填好的不用重填" do
      add_to_cart(@shirt, options: %w[S 藍])
      assert_no_difference("Order.count") do
        submit_checkout(expected_total: 1300, email: "not-an-email", phone: "123", district: "板橋區", invoice_type: "company", invoice_tax_id: "12345678", agreed: "0")
      end
      assert_response :unprocessable_content
      assert_select ".form-errors li", minimum: 5
      assert_select "input[name='checkout_form[customer_name]'][value='王小明']"
    end

    test "沒有選付款方式，或選了沒開放的，都不成立" do
      add_to_cart(@shirt, options: %w[S 藍])
      [ "", "newebpay:credit", "ecpay:bitcoin", "bank_transfer:transfer" ].each do |choice|
        assert_no_difference("Order.count") { submit_checkout(expected_total: 1300, payment_choice: choice) }
        assert_response :unprocessable_content
      end
    end

    # 條碼繳費要好幾個工作天才會通知，只有一件的原作不能壓這麼久
    test "條碼繳費會先講要等幾天，買原作時不能選" do
      slow = "input[name='checkout_form[payment_choice]'][value='ecpay:barcode']"
      add_to_cart(@shirt, options: %w[S 藍])
      get checkout_path
      assert_select slow
      assert_select ".choice", /超商條碼繳費.*1 到 5 個工作天/m

      @method = shipping_method(handles_art: true)
      add_to_cart(create_original(price: 12_000))
      get checkout_path
      assert_select slow, 0
      assert_no_difference("Order.count") { submit_checkout(expected_total: 14_700, payment_choice: "ecpay:barcode") }
      assert_response :unprocessable_content
      assert_difference("Order.count") { submit_checkout(expected_total: 14_700, payment_choice: "ecpay:cvs") }
      order = Order.last
      assert order.one_of_a_kind?

      get order_path(order)
      assert_select "input[name=payment_choice][value='ecpay:barcode']", 0
      assert_no_difference("Payment.count") { post order_payments_path(order), params: { payment_choice: "ecpay:barcode" } }
    end

    test "選條碼繳費時，訂單頁畫出店員刷得到的三段條碼" do
      add_to_cart(@shirt, options: %w[S 藍])
      submit_checkout(expected_total: 1300, payment_choice: "ecpay:barcode")
      order = Order.last
      order.payments.last.update!(status: "awaiting", store_code: "1512286CY 1557353626381922 12285Y000000800")

      get order_path(order)
      assert_select ".barcodes figure", 3
      assert_select ".barcodes svg[role=img][aria-label='條碼 1557353626381922'] path[d]"
      assert_select ".barcodes figcaption", "12285Y000000800"
    end

    test "正式環境的客人看不到測試金流，也不能直接送出" do
      add_to_cart(@shirt, options: %w[S 藍])
      in_production_mode do
        get checkout_path
        assert_select "input[name='checkout_form[payment_choice]']", 0
        assert_select "button[disabled]", /送出訂單/
        assert_no_difference("Order.count") { submit_checkout(expected_total: 1300) }
      end
    end

    test "金流連不上時，訂單還在，可以換一種方式付" do
      enable_provider("line_pay")
      stub_request(:post, %r{/v4/payments/request}).to_timeout
      add_to_cart(@shirt, options: %w[S 藍])
      submit_checkout(expected_total: 1300, payment_choice: "line_pay:line_pay")
      order = Order.last
      assert_redirected_to order_path(order)
      follow_redirect!
      assert_select "form[action=?]", order_payments_path(order)
      post order_payments_path(order), params: { payment_choice: "ecpay:credit" }
      assert_select "form[action*='AioCheckOut']"
      assert_equal %w[failed pending], order.payments.pluck(:status)
    end

    test "刷卡失敗回到訂單頁：先看到原因，再選一次就能付" do
      add_to_cart(@shirt, options: %w[S 藍])
      submit_checkout(expected_total: 1300)
      order = Order.last
      first = order.payments.last
      post payment_return_path("ecpay"), params: PaymentSimulator::Payloads.ecpay_result(trade_for(first), code: "10100058", message: "付款失敗(p.ecpay.com.tw/5DD6AAF)")
      follow_redirect!
      assert_select ".order__main > .form-errors:first-child", /3D 驗證沒有完成/
      assert_select ".order__main form[action='#{order_payments_path(order)}']"

      post order_payments_path(order), params: { payment_choice: "ecpay:credit" }
      second = order.payments.order(:id).last
      assert_not_equal first.merchant_trade_no, second.merchant_trade_no, "綠界不收重複的交易編號"
      post payment_return_path("ecpay"), params: PaymentSimulator::Payloads.ecpay_result(trade_for(second))
      follow_redirect!
      assert_select ".form-errors", count: 0
      assert order.reload.paid?
    end

    test "別人的訂單看不到、付不了，猜編號也一樣" do
      order = place_order(@shirt.variants.first)
      [ order_path(order), order_path("000000-AAAAA") ].each do |path|
        get path
        assert_response :see_other
        assert_match order_lookup_path, response.location
      end
      post order_payments_path(order), params: { payment_choice: "ecpay:credit" }
      assert_response :not_found
      cookies["order_#{order.number.delete("-")}"] = order.id.to_s
      get order_path(order)
      assert_response :see_other
    end

    test "信裡的連結換成 cookie，網址不留權杖" do
      order = place_order(@shirt.variants.first)
      get order_access_path(token: order.access_token)
      assert_redirected_to order_path(order)
      assert_equal "no-referrer", response.headers["Referrer-Policy"]
      follow_redirect!
      assert_response :ok
      assert_not_includes response.body, order.access_token
      get order_access_path(token: "x" * 40)
      assert_response :not_found
    end

    test "找回訂單：對不對都回同一個畫面，只寄給下單的信箱" do
      order = place_order(@shirt.variants.first)
      assert_enqueued_jobs 1, only: ActionMailer::MailDeliveryJob do
        [ [ order.number, "someone@example.com" ], [ "000000-AAAAA", order.email ], [ order.number.downcase, " #{order.email.upcase} " ] ].each do |number, email|
          post orders_lookup_path, params: { number:, email: }
          assert_redirected_to order_lookup_path(sent: 1)
        end
      end
      3.times { post orders_lookup_path, params: { number: "a", email: "b" } }
      assert_response :too_many_requests
    end

    test "別的網站不能替客人送出訂單" do
      add_to_cart(@shirt, options: %w[S 藍])
      with_forgery_protection do
        assert_no_difference("Order.count") { submit_checkout(expected_total: 1300) }
        assert_response :redirect
        assert_match(/失效/, flash[:alert])
      end
    end

    private
      def variant(*options) = @shirt.variants.reload.find { |candidate| candidate.options == options }

      def add_to_cart(product, options: [], quantity: 1)
        post cart_items_path, params: { product: product.slug, quantity:, options: options.each_with_index.to_h { |value, index| [ index.to_s, value ] } }
      end

      def submit_checkout(expected_total:, **overrides)
        form = { customer_name: "王小明", email: "buyer@example.com", phone: "0912-345-678", shipping_method_id: @method.id, city: "臺北市", district: "中正區",
          address_line: "重慶南路一段 122 號", invoice_type: "personal", payment_choice: "ecpay:credit", agreed: "1", expected_total: }
        post checkout_path, params: { checkout_form: form.merge(overrides) }
      end
  end
end
