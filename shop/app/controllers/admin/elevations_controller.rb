module Admin
  # 進入敏感頁面前再確認一次密碼。登入中的電腦被別人碰到時，金鑰與退款不會直接曝光
  class ElevationsController < BaseController
    open_to_staff
    layout "admin_auth"
    skip_before_action :require_two_factor
    rate_limit to: 8, within: 10.minutes, only: :create, by: -> { "user-#{current_user&.id}" }, with: :slow_down

    def new
      session[:return_to] = safe_path(params[:return_to]) if params[:return_to].present?
    end

    def create
      if current_user.authenticate(params[:password].to_s)
        admin_session.elevate!
        redirect_to return_path, status: :see_other
      else
        audit("elevation.failed", current_user)
        flash.now[:alert] = "密碼不正確"
        render :new, status: :unprocessable_content
      end
    end

    private
      def slow_down
        flash.now[:alert] = "嘗試太多次了，請過幾分鐘再試"
        render :new, status: :too_many_requests
      end
  end
end
