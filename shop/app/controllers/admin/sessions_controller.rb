module Admin
  class SessionsController < BaseController
    include AdminSignIn

    open_to_staff
    layout "admin_auth"
    skip_before_action :require_sign_in, :require_two_factor, :authorize, :touch_session
    rate_limit to: 10, within: 3.minutes, only: :create, name: "address", with: :slow_down
    rate_limit to: 30, within: 15.minutes, only: :create, name: "account", by: -> { params[:email_address].to_s.strip.downcase.first(254) }, with: :slow_down

    def new
      redirect_to admin_root_path, status: :see_other if staff?
    end

    def create
      email = params[:email_address].to_s.strip.downcase
      user = User.active.authenticate_by(email_address: email, password: params[:password].to_s)
      if user.nil?
        # 帳號存不存在都走同一條路、回同一句話，不讓人拿來試探有哪些帳號
        AuditLog.record!("session.failed", subject: User.find_by(email_address: email), user: nil)
        flash.now[:alert] = "Email 或密碼不正確"
        render :new, status: :unprocessable_content
      elsif user.two_factor?
        ask_for_otp(user)
      else
        complete_sign_in(user, via: "password")
      end
    end

    def destroy
      end_admin_session
      reset_session
      redirect_to new_admin_session_path, notice: "已登出", status: :see_other
    end

    private
      def slow_down
        flash.now[:alert] = "嘗試太多次了，請過幾分鐘再試"
        render :new, status: :too_many_requests
      end
  end
end
