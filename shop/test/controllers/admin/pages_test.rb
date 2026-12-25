require "test_helper"

module Admin
  # 有資料時，後台每一頁都要打得開
  class PagesTest < ActionDispatch::IntegrationTest
    test "擁有者看得到每一頁" do
      records = sample_records
      sign_in
      paths = Rails.application.routes.routes.filter_map do |route|
        controller = route.defaults[:controller].to_s
        next unless controller.start_with?("admin/") && route.verb == "GET"

        path = route.path.spec.to_s.delete_suffix("(.:format)").gsub(/:(\w+)/) { ERB::Util.url_encode(records.fetch(controller.delete_prefix("admin/")).fetch($1.to_sym).to_s) }
        path unless controller.in?(%w[admin/sessions admin/otp_challenges admin/google_connections])
      end
      assert_operator paths.size, :>, 40
      paths.each do |path|
        get path
        assert_response :ok, path
        assert_no_match(/translation missing|Translation missing/i, response.body, path)
      end
    end

    test "剛安裝好、什麼資料都沒有時也打得開" do
      sign_in
      [ admin_root_path, admin_products_path, admin_collections_path, admin_inventory_index_path, admin_orders_path, admin_inquiries_path, admin_payment_providers_path, admin_payment_events_path,
        admin_themes_path, admin_menus_path, admin_pages_path, admin_media_assets_path, admin_analytics_path, admin_integrations_path, admin_settings_path, admin_shipping_methods_path, admin_users_path, admin_audit_logs_path ].each do |path|
        get path
        assert_response :ok, path
      end
      get root_path
      assert_response :ok
    end

    private
      def sample_records
        shirt = create_shirt
        painting = create_original(price: 0, price_on_request: true)
        collection = Collection.create!(title: "系列", published: true, products: [ shirt, painting ])
        order = place_order(shirt.variants.first, quantity: 2)
        payment, = start_payment(order)
        Payments::Apply.call(payment, Gateways::Result.new(outcome: :paid, merchant_trade_no: payment.merchant_trade_no, amount: payment.amount, provider_trade_no: "T1"))
        inquiry = Inquiry.create!(product: painting, product_title: painting.title, name: "林小姐", email: "lin@example.com", message: "請問價格")
        inquiry.quotes.create!(variant: painting.variants.first, price: 88_000, expires_at: 3.days.from_now)
        theme = Theme.create_from_preset!("plaster").tap { |created| created.publish!(user: nil) }
        Menu.ensure_all!
        page = Page.create!(title: "關於我們", body: "<p>你好</p>", published: true)
        MediaAsset.create!(filename: "a.webp", width: 10, height: 10, byte_size: 10, dominant_color: "#ffffff")
        {
          "products" => { slug: shirt.slug }, "collections" => { slug: collection.slug }, "inventory" => { id: shirt.variants.first.id }, "orders" => { number: order.number },
          "inquiries" => { id: inquiry.id }, "shipping_methods" => { id: ShippingMethod.first.id }, "payment_providers" => { code: "ecpay" }, "payment_events" => { id: PaymentEvent.first.id },
          "themes" => { id: theme.id }, "theme_versions" => { theme_id: theme.id }, "menus" => { handle: "main" }, "pages" => { slug: page.slug }, "integrations" => { code: "google" },
          "users" => { id: create_user(role: "editor").id }
        }
      end
  end
end
