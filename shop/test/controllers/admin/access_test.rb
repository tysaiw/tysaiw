require "test_helper"

module Admin
  # 逐一打每一條後台路由。以後新增頁面忘了擋權限，這裡會先失敗
  class AccessTest < ActionDispatch::IntegrationTest
    Endpoint = Data.define(:verb, :path, :controller, :action) do
      def to_s = "#{verb.upcase} #{path}"
      def permission = "#{controller}_controller".camelize.constantize.required_permission
    end

    ENDPOINTS = Rails.application.routes.routes.filter_map do |route|
      next unless route.defaults[:controller].to_s.start_with?("admin/")

      path = route.path.spec.to_s.delete_suffix("(.:format)").gsub(/:\w+/, "1")
      Endpoint.new(route.verb.downcase, path, route.defaults[:controller], route.defaults[:action])
    end.freeze
    # 登入前本來就要打得開的頁面
    SIGN_IN = %w[admin/sessions admin/otp_challenges].freeze

    test "路由都有列進來" do
      assert_operator ENDPOINTS.size, :>, 90
      assert_equal %w[admin/otp_challenges admin/sessions], (ENDPOINTS.map(&:controller) & SIGN_IN).sort
    end

    test "沒登入時，每一頁都導去登入，每個 API 都回 401" do
      (ENDPOINTS.reject { |endpoint| SIGN_IN.include?(endpoint.controller) }).each do |endpoint|
        process(endpoint.verb, endpoint.path)
        assert_redirected_to new_admin_session_path, endpoint.to_s
        process(endpoint.verb, endpoint.path, headers: { "Accept" => "application/json" })
        assert_response :unauthorized, endpoint.to_s
      end
    end

    %w[manager editor].each do |role|
      test "#{role} 打不開沒有權限的功能" do
        user = sign_in(role:)
        denied, allowed = ENDPOINTS.reject { |endpoint| endpoint.permission == :none }.partition { |endpoint| !user.can?(endpoint.permission) }
        assert_operator denied.size, :>, 10
        denied.each do |endpoint|
          process(endpoint.verb, endpoint.path)
          assert_response :forbidden, endpoint.to_s
        end
        allowed.select { |endpoint| endpoint.verb == "get" }.each do |endpoint|
          process(endpoint.verb, endpoint.path)
          assert_not_equal 403, response.status, endpoint.to_s
        end
      end
    end

    test "沒開兩步驟驗證的帳號，在正式環境只能去設定" do
      with_two_factor_required do
        sign_in
        ENDPOINTS.reject { |endpoint| SIGN_IN.include?(endpoint.controller) || endpoint.controller.in?(%w[admin/two_factors admin/elevations]) }.each do |endpoint|
          process(endpoint.verb, endpoint.path)
          assert_redirected_to admin_two_factor_path, endpoint.to_s
        end
      end
    end

    test "敏感操作要在 15 分鐘內輸入過密碼" do
      user = sign_in
      lose_elevation(user)
      enable_provider("ecpay")
      order = place_order(create_product.variants.first)
      [
        [ :get, edit_admin_payment_provider_path("ecpay") ], [ :patch, admin_payment_provider_path("ecpay") ], [ :post, use_test_account_admin_payment_provider_path("ecpay") ],
        [ :get, admin_users_path ], [ :patch, admin_user_path(user) ], [ :delete, admin_user_path(user) ], [ :post, reset_two_factor_admin_user_path(user) ],
        [ :post, admin_order_refunds_path(order) ], [ :get, export_admin_orders_path ],
        [ :get, edit_admin_integration_path("google") ], [ :get, admin_google_connect_path ], [ :delete, admin_two_factor_path ], [ :post, recovery_codes_admin_two_factor_path ]
      ].each do |verb, path|
        process(verb, path)
        assert_redirected_to new_admin_elevation_path, "#{verb} #{path}"
      end

      post admin_elevation_path, params: { password: "wrong" }
      assert_response :unprocessable_content
      get admin_users_path
      assert_redirected_to new_admin_elevation_path
      post admin_elevation_path, params: { password: SignIn::PASSWORD }
      assert_redirected_to admin_users_path
      get admin_users_path
      assert_response :ok
    end

    test "後台頁面不留在快取裡，也沒有開放內嵌" do
      sign_in
      get admin_root_path
      assert_equal "no-store", response.headers["Cache-Control"]
      assert_equal "SAMEORIGIN", response.headers["X-Frame-Options"]
      assert_match "frame-ancestors 'self'", response.headers["Content-Security-Policy"]
    end

    test "程式裡寫的每一種操作紀錄都有名稱" do
      used = Dir[Rails.root.join("{app,lib}/**/*.{rb,rake}")].flat_map { |file| File.read(file).scan(/(?:\baudit\(|AuditLog\.record!\(|\bsave\()\s*(?:[^"\n]*\?\s*)?"([a-z_]+\.[a-z_]+)"(?:\s*:\s*"([a-z_]+\.[a-z_]+)")?/) }.flatten.compact.uniq
      assert_operator used.size, :>, 45
      assert_empty used - AuditLog::ACTIONS.keys
    end
  end
end
