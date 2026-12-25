require "test_helper"
require "rake"

class ShopTasksTest < ActiveSupport::TestCase
  setup { Rails.application.load_tasks unless Rake::Task.task_defined?("shop:owner") }

  test "產生的金鑰夠長，每次都不同" do
    first, second = Array.new(2) { run_task("shop:secrets") }
    assert_match(/^SECRET_KEY_BASE=\h{128}$/, first)
    assert_match(/^DATA_ENCRYPTION_KEY=\h{64}$/, first)
    assert_not_equal first, second
  end

  test "建立擁有者，再跑一次就是重設密碼並登出所有裝置" do
    password = run_task("shop:owner", "EMAIL" => " Boss@Example.com ", "NAME" => "店主")[/密碼：(\S+)/, 1]
    user = User.find_by!(email_address: "boss@example.com")
    assert user.authenticate(password)
    assert_equal [ "owner", "店主" ], [ user.role, user.name ]

    _, token = AdminSession.start!(user:, ip_address: "192.0.2.1", user_agent: "x")
    user.update_columns(active: false)
    run_task("shop:owner", "EMAIL" => "boss@example.com")
    assert_not user.reload.authenticate(password)
    assert user.active?
    assert_nil AdminSession.find_active(token)
    assert_equal %w[user.created password.changed], AuditLog.order(:id).pluck(:action)
  end

  test "把所有人登出" do
    2.times { AdminSession.start!(user: create_user, ip_address: "192.0.2.1", user_agent: "x") }
    assert_match(/2 個裝置/, run_task("shop:sign_out_everyone"))
    assert_equal 0, AdminSession.count
  end

  test "關閉遺失的兩步驟驗證" do
    user = create_user(two_factor: true)
    run_task("shop:reset_two_factor", "EMAIL" => user.email_address)
    assert_not user.reload.two_factor?
  end

  private
    def run_task(name, env = {})
      previous = ENV.to_h.slice("EMAIL", "NAME")
      ENV.update(env)
      Rake::Task[name].reenable
      out, = capture_io { Rake::Task[name].invoke }
      out
    ensure
      %w[EMAIL NAME].each { |key| ENV[key] = previous[key] }
    end
end
