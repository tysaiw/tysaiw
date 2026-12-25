require "test_helper"

module Admin
  class SettingsTest < ActionDispatch::IntegrationTest
    setup { sign_in }

    test "店家資料、關店公告與保留時間" do
      patch admin_settings_path, params: { store_setting: { name: "新店名", contact_email: "shop@example.com", contact_phone: "02-2345-6789", open: "0", closed_message: "搬家中", instant_hold_minutes: "30" } }
      assert_redirected_to admin_settings_path
      assert_equal [ "新店名", false, 30 ], StoreSetting.current.then { |store| [ store.name, store.open, store.instant_hold_minutes ] }
      patch admin_settings_path, params: { store_setting: { instant_hold_minutes: "9999", contact_email: "x" } }
      assert_response :unprocessable_content
    end

    test "追蹤碼只收平台規定的格式，不收程式碼" do
      store = StoreSetting.current
      [ "<script>alert(1)</script>", "G-abc\"><script>", "UA-12345", "G-ABC123DEF4\nx" ].each { |value| assert_not store.tap { store.ga4_measurement_id = value }.valid?, value }
      store.ga4_measurement_id = " G-ABC123DEF4 "
      assert store.valid?
      [ "123", "abc", "12345678'" ].each { |value| assert_not store.tap { store.meta_pixel_id = value }.valid?, value }
    end

    test "配送方式：新增、停用後結帳就選不到" do
      create_product
      post admin_shipping_methods_path, params: { shipping_method: { name: "宅配", fee: "120", active: "1", requires_address: "1" } }
      method = ShippingMethod.last
      assert_redirected_to admin_shipping_methods_path
      cart = cart_with([ Variant.last, 1 ])
      assert_equal [ method ], cart.shipping_options.to_a
      patch admin_shipping_method_path(method), params: { shipping_method: { active: "0" } }
      assert_empty cart.shipping_options.to_a
      post admin_shipping_methods_path, params: { shipping_method: { name: "", fee: "-1" } }
      assert_response :unprocessable_content
    end

    test "選單、頁面與系列" do
      post admin_pages_path, params: { page: { title: "關於我們", body: "<p>你好</p><script>alert(1)</script>", published: "1" } }
      page = Page.last
      assert_equal "<p>你好</p>", page.body
      patch admin_page_path(page), params: { page: { published: "0" } }
      get page_path(page)
      assert_select "meta[name=robots][content=noindex]", 1, "還沒公開的頁面只給後台的人預覽"
      open_session { |visitor| visitor.get(page_path(page)) && visitor.assert_response(:not_found) }

      Menu.ensure_all!
      patch admin_menu_path("main"), params: { menu: { items: [ { label: "壞", url: "javascript:alert(1)" }, { label: "全部", url: "/collections/all" } ].to_json } }
      assert_match(/1 個項目/, flash[:alert])
      get root_path
      assert_select "a[href='/collections/all']", minimum: 1
      patch admin_menu_path("main"), params: { menu: { items: "{" } }
      assert_response :see_other

      product = create_product
      post admin_collections_path, params: { collection: { title: "夏季", published: "1", product_ids: [ product.id ] } }
      collection = Collection.last
      get collection_path(collection)
      assert_response :ok
      patch bulk_admin_products_path, params: { operation: "collected", collection_id: collection.id, ids: [ product.id, product.id ] }
      assert_equal 1, collection.collection_products.count
      delete admin_collection_path(collection)
      assert Product.exists?(product.id)
    end

    test "調整庫存：進貨、報廢、盤點，亂填的不收" do
      variant = create_product(stock: 5).variants.first
      [ [ "receive", "3", 8 ], [ "remove", "2", 6 ], [ "count", "10", 10 ], [ "receive", "-1", 10 ], [ "receive", "abc", 10 ], [ "remove", "99", 10 ], [ "steal", "1", 10 ] ].each do |mode, quantity, expected|
        post adjust_admin_inventory_path(variant), params: { mode:, quantity: }
        assert_response :see_other
        assert_equal expected, variant.reload.on_hand, "#{mode} #{quantity}"
      end
      post adjust_admin_inventory_path(variant), params: { mode: "inline", quantity: "7", seen: "10" }
      assert_equal 7, variant.reload.on_hand
      get admin_inventory_path(variant)
      assert_response :ok
      painting = create_original.variants.first
      post adjust_admin_inventory_path(painting), params: { mode: "receive", quantity: "1" }
      assert_equal 1, painting.reload.on_hand
    end
  end
end
