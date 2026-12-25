require "test_helper"

module Admin
  class ProductsTest < ActionDispatch::IntegrationTest
    setup { sign_in(role: "editor") }

    test "新增有規格的商品，改規格、改庫存、下架再上架" do
      post admin_products_path, params: { product: { kind: "standard", title: "工作襯衫", status: "active", option_names: %w[尺寸], variants_attributes: {
        "0" => { option1: "S", price: "1200", stock: "3", stock_seen: "0", track_inventory: "1" }, "1" => { option1: "M", price: "1300", stock: "2", stock_seen: "0", track_inventory: "1" }
      } } }
      product = Product.last
      assert_redirected_to edit_admin_product_path(product)
      assert_equal [ [ "S", 1200, 3 ], [ "M", 1300, 2 ] ], product.variants.map { |variant| [ variant.option1, variant.price, variant.on_hand ] }

      small, medium = product.variants.to_a
      patch admin_product_path(product), params: { product: { title: product.title, status: "active", option_names: %w[尺寸], variants_attributes: {
        "0" => { id: small.id, option1: "S", price: "1250", stock: "5", stock_seen: "3", track_inventory: "1" }, "1" => { id: medium.id, _destroy: "1" }
      } } }
      assert_equal [ [ "S", 1250, 5 ] ], product.reload.variants.map { |variant| [ variant.option1, variant.price, variant.on_hand ] }

      patch bulk_admin_products_path, params: { operation: "unpublished", ids: [ product.id ] }
      assert_not product.reload.on_sale?
      patch bulk_admin_products_path, params: { operation: "published", ids: [ product.id ] }
      assert product.reload.on_sale?
      assert_equal %w[product.created product.updated product.unpublished product.published], AuditLog.where(subject_type: "Product").order(:id).pluck(:action)
    end

    test "編輯期間有人下單，存檔不會把賣掉的加回來" do
      product = create_product(stock: 10)
      variant = product.variants.first
      Inventory::Ledger.adjust!(variant, -4, note: "期間賣出")
      patch admin_product_path(product), params: { product: { title: product.title, status: "active", variants_attributes: { "0" => { id: variant.id, price: "680", stock: "10", stock_seen: "10", track_inventory: "1" } } } }
      assert_equal 6, variant.reload.on_hand
    end

    test "原作只有一件" do
      painting = create_original
      variant = painting.variants.first
      patch admin_product_path(painting), params: { product: { title: painting.title, status: "active", variants_attributes: { "0" => { id: variant.id, price: "68000", stock: "2", stock_seen: "1", track_inventory: "1" } } } }
      assert_response :unprocessable_content
      assert_equal 1, variant.reload.on_hand
    end

    test "沒填價格不能上架，但可以改成洽詢" do
      post admin_products_path, params: { product: { kind: "original", title: "無題", status: "active", variants_attributes: { "0" => { price: "", stock: "1", track_inventory: "1" } } } }
      assert_response :unprocessable_content
      post admin_products_path, params: { product: { kind: "original", title: "無題", status: "active", price_on_request: "1", variants_attributes: { "0" => { price: "", stock: "1", track_inventory: "1" } } } }
      assert_response :see_other
      get product_path(Product.last)
      assert_select "form[action=?]", product_inquiries_path(Product.last)
    end

    test "有未付款訂單的商品不能刪，賣過的刪了訂單還在" do
      product = create_product
      order = place_order(product.variants.first)
      assert_no_difference("Product.count") { delete admin_product_path(product) }
      assert_match(/未付款/, flash[:alert])
      Orders::Cancel.call(order, reason: "store")
      assert_difference("Product.count", -1) { delete admin_product_path(product) }
      assert_equal "帆布提袋", order.order_items.reload.first.title
    end

    test "改不到別的商品的規格，也不能直接寫庫存欄位" do
      mine, other = create_product(title: "甲"), create_product(title: "乙")
      patch admin_product_path(mine), params: { product: { title: "甲", variants_attributes: { "0" => { id: other.variants.first.id, price: "1" } } } }
      assert_response :not_found
      assert_equal 680, other.variants.first.reload.price
      patch admin_product_path(mine), params: { product: { title: "甲", kind: "original", variants_attributes: { "0" => { id: mine.variants.first.id, price: "680", on_hand: "999", reserved: "5" } } } }
      assert_equal [ "standard", 5, 0 ], [ mine.reload.kind, *mine.variants.first.then { |variant| [ variant.on_hand, variant.reserved ] } ]
    end
  end
end
