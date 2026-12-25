require "test_helper"

class HousekeepingJobTest < ActiveSupport::TestCase
  test "清掉過期的登入、購物車與舊紀錄，訂單不動" do
    user = create_user
    AdminSession.start!(user:, ip_address: "192.0.2.1", user_agent: "x")
    variant = create_product.variants.first
    cart_with([ variant, 1 ])
    order = place_order(variant)
    start_payment(order)
    AuditLog.record!("settings.updated", user:)

    travel(100.days) { HousekeepingJob.perform_now }
    assert_equal [ 0, 0 ], [ AdminSession.count, Cart.count ]
    assert_equal [ 1, 1 ], [ PaymentEvent.where(kind: "request").count, AuditLog.count ]
    travel(3.years) { HousekeepingJob.perform_now }
    assert_equal [ 0, 0 ], [ PaymentEvent.count, AuditLog.count ]
    assert Order.exists?(order.id)
  end

  test "排程裡寫的工作都存在" do
    schedule = YAML.load_file(Rails.root.join("config/recurring.yml"), aliases: true).fetch("production")
    schedule.each_value { |entry| assert entry["class"].nil? || entry["class"].constantize.method_defined?(:perform) }
    assert_includes schedule.values.pluck("class"), "Payments::ReconcileJob"
  end
end
