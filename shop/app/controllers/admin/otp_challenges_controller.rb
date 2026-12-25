module Admin
  class OtpChallengesController < BaseController
    include AdminSignIn

    open_to_staff
    layout "admin_auth"
    skip_before_action :require_sign_in, :require_two_factor, :authorize, :touch_session
    before_action :load_pending_user
    rate_limit to: 10, within: 5.minutes, only: :create, with: :slow_down

    def new
    end

    def create
      code = params[:code].to_s.strip.first(20)
      if code.gsub(/\s/, "").match?(/\A\d{6}\z/)
        return complete_sign_in(@user, via: "otp") if @user.verify_otp(code)
      elsif @user.redeem_recovery_code(code)
        return complete_sign_in(@user, via: "recovery_code")
      end

      flash.now[:alert] = @user.reload.otp_locked? ? "錯誤太多次，請 #{User::OTP_LOCK.in_minutes.to_i} 分鐘後再試" : "驗證碼不正確，請用最新的一組"
      render :new, status: :unprocessable_content
    end

    private
      def load_pending_user
        @user = otp_user
        redirect_to new_admin_session_path, alert: "驗證逾時，請重新登入", status: :see_other unless @user
      end

      def slow_down
        flash.now[:alert] = "嘗試太多次了，請過幾分鐘再試"
        render :new, status: :too_many_requests
      end
  end
end
