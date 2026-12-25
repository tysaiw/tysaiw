module SignIn
  PASSWORD = "correct horse battery".freeze

  def sign_in(role: "owner", user: create_user(role:))
    post admin_session_path, params: { email_address: user.email_address, password: PASSWORD }
    assert_response :see_other
    user
  end

  # 登入超過 15 分鐘之後的狀態，敏感操作要重新輸入密碼
  def lose_elevation(user) = AdminSession.where(user:).update_all(elevated_at: 1.hour.ago)
end
