module Admin
  # 後台控制器的共同基礎。
  #
  # 每個控制器都要宣告 permission（或明講 open_to_staff），沒宣告就直接報錯，
  # 不會因為漏寫一行就把頁面開放給所有角色。
  class BaseController < ApplicationController
    include AdminIdentity

    class PermissionNotDeclared < StandardError; end

    layout "admin"
    default_form_builder AdminFormBuilder
    class_attribute :required_permission, instance_accessor: false

    before_action :require_sign_in
    before_action :require_two_factor
    before_action :authorize
    before_action :touch_session
    after_action :forbid_caching

    rescue_from ActiveRecord::RecordNotFound, with: :render_missing
    rescue_from ActionController::InvalidAuthenticityToken, with: :render_expired_form

    class << self
      def permission(name)
        raise ArgumentError, "未知的權限 #{name}" unless User::PERMISSION_LABELS.key?(name)

        self.required_permission = name
      end

      def open_to_staff = self.required_permission = :none

      # 看金鑰、改權限、退款之類的動作，要求 15 分鐘內重新輸入過密碼
      def require_elevation(**options) = before_action(:ensure_elevated, **options)
    end

    private
      def require_sign_in
        return if current_user

        session[:return_to] = request.fullpath if request.get? && !request.xhr?
        respond_to do |format|
          format.html { redirect_to new_admin_session_path, status: :see_other }
          format.any { head :unauthorized }
        end
      end

      def require_two_factor
        redirect_to admin_two_factor_path, status: :see_other if two_factor_pending?
      end

      def authorize
        needed = self.class.required_permission || raise(PermissionNotDeclared, self.class.name)
        return if needed == :none || current_user.can?(needed)

        respond_to do |format|
          format.html { render "admin/shared/forbidden", status: :forbidden }
          format.any { head :forbidden }
        end
      end

      def ensure_elevated
        return if admin_session.elevated?

        # 送出表單或下載檔案時才發現過期的話，確認完回到原本那一頁，請對方再按一次
        page = request.get? && request.format.html?
        session[:return_to] = page ? request.fullpath : (safe_path(request.referer) || admin_root_path)
        redirect_to new_admin_elevation_path, alert: ("確認身分之後，請再做一次剛才的動作" unless page), status: :see_other
      end

      def touch_session = admin_session.seen!

      # 後台頁面有顧客資料，不留在瀏覽器或代理的快取裡
      def forbid_caching = response.headers["Cache-Control"] = "no-store"

      def audit(action, subject = nil, **details)
        AuditLog.record!(action, subject:, details:)
      end

      # 只接受本站後台的路徑，避免登入後被導到別的網站
      def safe_path(value)
        uri = URI.parse(value.to_s)
        return if uri.host && uri.host != request.host

        path = uri.path.to_s
        return unless path == "/admin" || path.start_with?("/admin/")

        [ path, uri.query.presence ].compact.join("?")
      rescue URI::InvalidURIError
        nil
      end

      def return_path = safe_path(session.delete(:return_to)) || admin_root_path

      # 表單送來的 id 清單。不是正整數的一律丟掉
      def id_list(value, limit: 500)
        Array(value).first(limit).filter_map { |item| Integer(item, exception: false) if item.is_a?(String) || item.is_a?(Integer) }.select(&:positive?).uniq
      end

      def paginate(scope, per_page: 40) = Pagination.new(scope, page: params[:page], per_page:)

      def render_missing
        respond_to do |format|
          format.html { render "admin/shared/missing", status: :not_found }
          format.any { head :not_found }
        end
      end

      def render_expired_form
        redirect_back_or_to admin_root_path, alert: "頁面停留太久，表單已經失效。請再送出一次。", status: :see_other
      end
  end
end
