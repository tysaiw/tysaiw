module Admin
  class TwoFactorsController < BaseController
    open_to_staff
    layout :layout_name
    skip_before_action :require_two_factor
    require_elevation only: %i[create destroy recovery_codes]
    rate_limit to: 10, within: 10.minutes, only: :create, by: -> { "user-#{current_user&.id}" }, with: -> { redirect_to admin_two_factor_path, alert: "嘗試太多次了，請過幾分鐘再試", status: :see_other }

    def show
      prepare_setup unless current_user.two_factor?
    end

    def create
      return redirect_to(admin_two_factor_path, status: :see_other) if current_user.two_factor?

      codes = current_user.enable_two_factor!(session[:otp_setup].to_s, params[:code].to_s) if session[:otp_setup].present?
      if codes
        session.delete(:otp_setup)
        current_user.admin_sessions.where.not(id: admin_session.id).destroy_all
        audit("two_factor.enabled", current_user)
        show_codes(codes)
      else
        flash.now[:alert] = "驗證碼不正確。請確認手機時間正確，再輸入最新的一組"
        prepare_setup
        render :show, status: :unprocessable_content
      end
    end

    def recovery_codes
      return redirect_to(admin_two_factor_path, status: :see_other) unless current_user.two_factor?

      audit("two_factor.codes_regenerated", current_user)
      show_codes(current_user.regenerate_recovery_codes!)
    end

    def destroy
      if Rails.configuration.x.require_two_factor
        redirect_to admin_two_factor_path, alert: "正式環境一定要開兩步驟驗證", status: :see_other
      else
        current_user.disable_two_factor!
        audit("two_factor.disabled", current_user)
        redirect_to admin_two_factor_path, notice: "已關閉兩步驟驗證", status: :see_other
      end
    end

    private
      def layout_name = two_factor_pending? ? "admin_auth" : "admin"

      def prepare_setup
        session[:otp_setup] ||= ROTP::Base32.random
        @secret = session[:otp_setup]
        @qr = RQRCode::QRCode.new(current_user.otp_provisioning_uri(@secret), level: :l)
      end

      def show_codes(codes)
        @codes = codes
        render :recovery_codes
      end
  end
end
