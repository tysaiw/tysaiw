require "test_helper"

module Admin
  class UsersTest < ActionDispatch::IntegrationTest
    test "改角色、停用、重設密碼後，那個人馬上被登出" do
      owner = sign_in
      editor = create_user(role: "editor")
      { role: "manager", active: "0", password: "another long secret" }.each do |field, value|
        editor.update!(active: true)
        _, token = AdminSession.start!(user: editor, ip_address: "192.0.2.1", user_agent: "x")
        patch admin_user_path(editor), params: { user: { name: editor.name, email_address: editor.email_address, role: editor.reload.role, active: "1", password: "" }.merge(field => value) }
        assert_redirected_to admin_users_path
        assert_nil AdminSession.find_active(token), field.to_s
      end
      assert_equal 1, owner.admin_sessions.count
    end

    test "不能把自己降級、停用或刪掉，最後一位擁有者也動不了" do
      owner = sign_in
      [ { role: "editor" }, { active: "0" } ].each do |change|
        patch admin_user_path(owner), params: { user: { name: owner.name, email_address: owner.email_address, role: "owner", active: "1" }.merge(change) }
        assert_match(/自己/, flash[:alert])
      end
      delete admin_user_path(owner)
      assert_match(/自己/, flash[:alert])
      assert owner.reload.then { |user| user.owner? && user.active? }

      other = create_user
      owner.update_columns(role: "editor")
      assert_not other.update(role: "editor")
      assert_not other.update(active: false)
      assert_not other.destroy
    end

    test "表單多塞的欄位不會生效" do
      sign_in
      post admin_users_path, params: { user: { name: "新人", email_address: "new@example.com", role: "editor", password: "a very long secret", otp_enabled_at: "2020-01-01", id: 999, password_digest: "x" } }
      user = User.find_by!(email_address: "new@example.com")
      assert_not user.two_factor?
      assert_not_equal 999, user.id
      post admin_users_path, params: { user: { name: "駭客", email_address: "x@example.com", role: "superuser", password: "a very long secret" } }
      assert_response :unprocessable_content
    end

    test "操作紀錄記下誰、從哪裡、做了什麼，密碼不會寫進去" do
      sign_in
      post admin_users_path, params: { user: { name: "新人", email_address: "new@example.com", role: "editor", password: "a very long secret" } }
      log = AuditLog.recent.first
      assert_equal [ "user.created", "測試管理者", "127.0.0.1", "新人" ], [ log.action, log.actor_name, log.ip_address, log.subject_label ]
      assert_not_includes AuditLog.all.to_json, "a very long secret"
      assert_raises(ActiveRecord::ReadOnlyRecord) { log.update!(action: "session.created") }
    end
  end
end
