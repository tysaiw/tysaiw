# 認出已登入的後台使用者。前台也會用到：預覽版型、預覽草稿商品、正式環境的測試付款
module AdminIdentity
  extend ActiveSupport::Concern

  COOKIE = Rails.env.production? ? "__Host-shop_admin" : "shop_admin"

  included { helper_method :current_user, :staff?, :two_factor_pending? }

  private
    def admin_session
      return @admin_session if defined?(@admin_session)

      @admin_session = AdminSession.find_active(cookies[COOKIE])
      Current.admin_session = @admin_session
      Current.user = @admin_session&.user
      @admin_session
    end

    def current_user = admin_session&.user

    # 完成登入，而且該設的兩步驟驗證都設好了
    def staff? = current_user.present? && !two_factor_pending?
    def two_factor_pending? = Rails.configuration.x.require_two_factor && !current_user.two_factor?

    def start_admin_session(user)
      record, token = AdminSession.start!(user:, ip_address: request.remote_ip, user_agent: request.user_agent)
      cookies[COOKIE] = { value: token, httponly: true, secure: Rails.env.production?, same_site: :lax, path: "/", expires: AdminSession::ABSOLUTE_TIMEOUT.from_now }
      @admin_session = record
      Current.admin_session = record
      Current.user = user
    end

    def end_admin_session
      admin_session&.destroy
      cookies.delete(COOKIE, path: "/", secure: Rails.env.production?)
      remove_instance_variable(:@admin_session) if defined?(@admin_session)
    end
end
