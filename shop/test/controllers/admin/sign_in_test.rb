require "test_helper"

module Admin
  class SignInTest < ActionDispatch::IntegrationTest
    test "帳號不存在和密碼錯誤，看到的畫面一樣" do
      user = create_user
      pages = [ [ user.email_address, "wrong password here" ], [ "nobody@example.com", SignIn::PASSWORD ] ].map do |email_address, password|
        post admin_session_path, params: { email_address:, password: }
        assert_response :unprocessable_content
        css_select(".flash, [role=alert]").to_s
      end
      assert_match(/不正確/, pages.first)
      assert_equal pages.first, pages.last
      assert_equal 2, AuditLog.where(action: "session.failed").count
      get admin_root_path
      assert_redirected_to new_admin_session_path
    end

    test "cookie 裡的權杖不會存進資料庫" do
      user = sign_in
      assert_not AdminSession.exists?(token_digest: cookies["shop_admin"])
      assert_equal AdminSession.digest(cookies["shop_admin"]), user.admin_sessions.first.token_digest
      assert_match(/httponly/i, response.headers["Set-Cookie"].to_s)
    end

    test "登入後只會回到本站的後台頁面" do
      user = create_user
      [ "https://evil.example/admin", "//evil.example/admin", "/admin/../../evil", "javascript:alert(1)", "/products/1", "/admin.evil.example" ].each do |target|
        sign_in(user:)
        get new_admin_elevation_path, params: { return_to: target }
        post admin_elevation_path, params: { password: SignIn::PASSWORD }
        destination = URI.parse(response.location)
        assert_equal "www.example.com", destination.host, target
        assert destination.path == "/admin" || destination.path.start_with?("/admin/"), target
      end

      get admin_products_path, params: { status: "draft" }
      delete admin_session_path
      get admin_products_path, params: { status: "draft" }
      post admin_session_path, params: { email_address: user.email_address, password: SignIn::PASSWORD }
      assert_redirected_to admin_products_path(status: "draft")
    end

    test "兩步驟驗證：沒輸入驗證碼進不去，同一組不能用兩次" do
      user = create_user(two_factor: true)
      totp = ROTP::TOTP.new(user.otp_secret)
      travel 1.minute
      password_step(user)
      assert_redirected_to new_admin_otp_challenge_path
      get admin_root_path
      assert_redirected_to new_admin_session_path

      code = totp.now
      post admin_otp_challenge_path, params: { code: "000000" }
      assert_response :unprocessable_content
      post admin_otp_challenge_path, params: { code: }
      assert_redirected_to admin_root_path

      delete admin_session_path
      password_step(user)
      post admin_otp_challenge_path, params: { code: }
      assert_response :unprocessable_content
    end

    test "驗證碼錯六次就鎖住，鎖住時對的也不收" do
      user = create_user(two_factor: true)
      travel 1.minute
      password_step(user)
      User::OTP_ATTEMPTS_BEFORE_LOCK.times { post admin_otp_challenge_path, params: { code: "000000" } }
      assert user.reload.otp_locked?
      post admin_otp_challenge_path, params: { code: ROTP::TOTP.new(user.otp_secret).now }
      assert_response :unprocessable_content
      travel User::OTP_LOCK + 1.minute
      password_step(user)
      post admin_otp_challenge_path, params: { code: ROTP::TOTP.new(user.otp_secret).now }
      assert_redirected_to admin_root_path
    end

    test "備援碼只能用一次，資料庫裡看不到原文" do
      user = create_user
      codes = user.enable_two_factor!(secret = ROTP::Base32.random, ROTP::TOTP.new(secret).now)
      raw = User.connection.select_value("SELECT otp_secret || recovery_code_digests::text FROM users WHERE id = #{user.id}")
      assert_not_includes raw, secret
      assert codes.none? { |code| raw.include?(code) }

      password_step(user)
      post admin_otp_challenge_path, params: { code: codes.first.upcase }
      assert_redirected_to admin_root_path
      delete admin_session_path
      password_step(user)
      post admin_otp_challenge_path, params: { code: codes.first }
      assert_response :unprocessable_content
    end

    test "開啟兩步驟驗證要輸入正確的驗證碼，其他裝置會被登出" do
      user = create_user
      _, other = AdminSession.start!(user:, ip_address: "192.0.2.1", user_agent: "other")
      sign_in(user:)
      get admin_two_factor_path
      secret = css_select(".mono").text.delete(" \n")
      post admin_two_factor_path, params: { code: "000000" }
      assert_response :unprocessable_content
      assert_not user.reload.two_factor?
      post admin_two_factor_path, params: { code: ROTP::TOTP.new(secret).now }
      assert_response :ok
      assert user.reload.two_factor?
      assert_nil AdminSession.find_active(other)
    end

    test "閒置 12 小時、滿 7 天、或帳號停用後要重新登入" do
      user = create_user
      sign_in(user:)
      travel(11.hours) { get admin_root_path and assert_response(:ok) }
      travel(24.hours) { get admin_root_path and assert_redirected_to(new_admin_session_path) }

      sign_in(user:)
      user.admin_sessions.update_all(last_seen_at: 8.days.from_now)
      travel(8.days) { get admin_root_path and assert_redirected_to(new_admin_session_path) }

      create_user
      sign_in(user:)
      user.update!(active: false)
      get admin_root_path
      assert_redirected_to new_admin_session_path
      post admin_session_path, params: { email_address: user.email_address, password: SignIn::PASSWORD }
      assert_response :unprocessable_content
    end

    test "一直猜密碼會被擋，換 IP 猜同一個帳號也會" do
      user = create_user
      11.times { post admin_session_path, params: { email_address: "a@example.com", password: "x" } }
      assert_response :too_many_requests

      31.times { |index| post admin_session_path, params: { email_address: user.email_address, password: "x" }, headers: { "REMOTE_ADDR" => "203.0.113.#{index}" } }
      assert_response :too_many_requests
      post admin_session_path, params: { email_address: user.email_address, password: SignIn::PASSWORD }, headers: { "REMOTE_ADDR" => "198.51.100.1" }
      assert_response :too_many_requests
    end

    test "別的網站送來的表單不會執行" do
      user = sign_in
      with_forgery_protection do
        patch admin_profile_path, params: { user: { name: "被改掉了" } }
        assert_redirected_to admin_root_path
        assert_equal "測試管理者", user.reload.name
        delete admin_session_path
        get admin_root_path
        assert_response :ok
      end
    end

    test "改密碼要輸入目前的密碼，改完其他裝置登出" do
      user = create_user
      _, other = AdminSession.start!(user:, ip_address: "192.0.2.1", user_agent: "other")
      sign_in(user:)
      change = { name: user.name, email_address: user.email_address, password: "a new long secret", password_confirmation: "a new long secret" }
      patch admin_profile_path, params: { user: change }
      assert_response :unprocessable_content
      patch admin_profile_path, params: { user: change.merge(password_challenge: SignIn::PASSWORD) }
      assert_redirected_to admin_profile_path
      assert_nil AdminSession.find_active(other)
      assert user.reload.authenticate("a new long secret")
    end

    test "太好猜的密碼不能用" do
      [ "short", "aaaaaaaaaaaaaaaa", "passwordpassword", "owner-the-second" ].each do |password|
        assert_not User.new(name: "甲", email_address: "owner@example.com", role: "owner", password:).valid?, password
      end
    end

    private
      def password_step(user) = post(admin_session_path, params: { email_address: user.email_address, password: SignIn::PASSWORD })
  end
end
