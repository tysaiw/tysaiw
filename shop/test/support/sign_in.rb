module SignIn
  PASSWORD = "correct horse battery".freeze

  def sign_in(role: "owner", user: create_user(role:))
    post admin_session_path, params: { email_address: user.email_address, password: PASSWORD }
    assert_response :see_other
    user
  end

  # 登入超過 15 分鐘之後的狀態，敏感操作要重新輸入密碼
  def lose_elevation(user) = AdminSession.where(user:).update_all(elevated_at: 1.hour.ago)

  # 測試環境預設不檢查 CSRF，要測的時候才打開
  def with_forgery_protection
    ActionController::Base.allow_forgery_protection = true
    yield
  ensure
    ActionController::Base.allow_forgery_protection = false
  end

  # 正式環境一定要開兩步驟驗證，開發與測試環境不強制
  def with_two_factor_required
    Rails.configuration.x.require_two_factor = true
    yield
  ensure
    Rails.configuration.x.require_two_factor = false
  end

  # 只切換「現在是不是正式環境」的判斷，設定與資料庫不變
  def in_production_mode
    Rails.env = "production"
    yield
  ensure
    Rails.env = "test"
  end
end
