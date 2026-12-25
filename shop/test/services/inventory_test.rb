require "test_helper"

class InventoryTest < ActiveSupport::TestCase
  test "下單保留、付款扣庫存、每一步都有紀錄" do
    variant = create_product(stock: 5).variants.first
    order = place_order(variant, quantity: 2)
    variant.reload
    assert_equal [ 5, 2, 3 ], [ variant.on_hand, variant.reserved, variant.available ]

    Inventory::Ledger.commit!(order)
    variant.reload
    assert_equal [ 3, 0, 3 ], [ variant.on_hand, variant.reserved, variant.available ]

    assert_equal %w[receive reserve sale], variant.inventory_movements.order(:id).pluck(:kind)
    assert_equal variant.on_hand, variant.inventory_movements.sum(:on_hand_delta)
    assert_equal variant.reserved, variant.inventory_movements.sum(:reserved_delta)
  end

  test "同一個動作重複執行不會重複扣" do
    variant = create_product(stock: 5).variants.first
    order = place_order(variant, quantity: 2)
    2.times { Inventory::Ledger.commit!(order) }
    Inventory::Ledger.release!(order)
    assert_equal 3, variant.reload.on_hand
    2.times { Inventory::Ledger.restock!(order) }
    assert_equal 5, variant.reload.on_hand
  end

  test "庫存欄位不能從模型直接改" do
    variant = create_product(stock: 5).variants.first
    assert_raises(ActiveRecord::ReadonlyAttributeError) { variant.on_hand = 99 }
    assert_raises(ActiveRecord::StatementInvalid) { Variant.where(id: variant.id).update_all(reserved: 6) }
  end

  test "盤點不能低於保留量" do
    variant = create_product(stock: 5).variants.first
    place_order(variant, quantity: 3)
    assert_raises(Inventory::InsufficientStock) { Inventory::Ledger.set_on_hand!(variant, 2) }
    Inventory::Ledger.set_on_hand!(variant, 3, note: "盤點")
    assert_equal 0, variant.reload.available
  end

  test "不追蹤庫存的規格不會產生異動" do
    product = create_product(stock: 0)
    product.variants.first.update!(track_inventory: false)
    order = place_order(product.variants.first.reload, quantity: 3)
    Inventory::Ledger.commit!(order)
    assert_equal 0, product.variants.first.inventory_movements.count
  end
end

# 真的開多條連線同時搶，所以不能包在測試交易裡
class OversellTest < ActiveSupport::TestCase
  self.use_transactional_tests = false

  teardown do
    tables = ApplicationRecord.connection.tables - %w[schema_migrations ar_internal_metadata]
    ApplicationRecord.connection.execute("TRUNCATE #{tables.map { |table| ApplicationRecord.connection.quote_table_name(table) }.join(", ")} RESTART IDENTITY CASCADE")
  end

  test "八個人同時搶一件原作，只有一個人買得到" do
    original = create_original
    method = shipping_method(handles_art: true)
    enable_provider("ecpay")
    forms = 8.times.map do
      cart = cart_with(original.variants.first)
      CheckoutForm.new(checkout_attributes(cart, method:)).tap { |form| form.source = cart }
    end

    results = Queue.new
    gate = Queue.new
    threads = forms.map do |form|
      Thread.new do
        ApplicationRecord.connection_pool.with_connection do
          gate.pop
          results << Orders::Place.call(source: Cart.find(form.source.id), form:)
        rescue Inventory::InsufficientStock, Orders::NothingToBuy => error
          results << error
        end
      end
    end
    forms.size.times { gate << true }
    threads.each(&:join)

    outcomes = Array.new(results.size) { results.pop }
    assert_equal 1, outcomes.grep(Order).size, outcomes.map(&:class).inspect
    assert_equal 1, Order.count
    variant = original.variants.first.reload
    assert_equal [ 1, 1 ], [ variant.on_hand, variant.reserved ]
  end

  test "兩張訂單以相反順序買同樣的商品不會死結" do
    first = create_product(title: "甲", stock: 50).variants.first
    second = create_product(title: "乙", stock: 50).variants.first
    method = shipping_method
    enable_provider("ecpay")

    threads = 6.times.map do |index|
      Thread.new do
        ApplicationRecord.connection_pool.with_connection do
          3.times do
            cart = cart_with(*(index.even? ? [ first, second ] : [ second, first ]).map { |variant| [ variant, 1 ] })
            form = CheckoutForm.new(checkout_attributes(cart, method:))
            form.source = cart
            order = Orders::Place.call(source: cart, form:)
            index % 3 == 0 ? Orders::Cancel.call(order, reason: "customer") : Inventory::Ledger.commit!(order)
          end
        end
      end
    end
    threads.each(&:join)

    [ first, second ].each do |variant|
      variant.reload
      assert_equal 0, variant.reserved
      assert_equal 50 - 12, variant.on_hand
      assert_equal variant.on_hand, variant.inventory_movements.sum(:on_hand_delta)
    end
  end

  test "同一筆付款通知同時到達兩次只入帳一次" do
    variant = create_product(stock: 5).variants.first
    order = place_order(variant, quantity: 2)
    payment, = start_payment(order)
    result = Gateways::Result.new(outcome: :paid, merchant_trade_no: payment.merchant_trade_no, amount: payment.amount, provider_trade_no: "T1")

    outcomes = Queue.new
    4.times.map { Thread.new { ApplicationRecord.connection_pool.with_connection { outcomes << Payments::Apply.call(Payment.find(payment.id), result) } } }.each(&:join)

    collected = Array.new(outcomes.size) { outcomes.pop }
    assert_equal({ paid: 1, already_paid: 3 }, collected.tally)
    assert_equal 3, variant.reload.on_hand
    assert_equal 1, order.reload.order_events.where(kind: "paid").count
  end
end
