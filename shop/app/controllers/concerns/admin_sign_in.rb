# 密碼與第二步驗證都通過之後的共同收尾
module AdminSignIn
  extend ActiveSupport::Concern

  OTP_WINDOW = 10.minutes
  SIGN_IN_LABELS = { "password" => "密碼", "otp" => "密碼與驗證碼", "recovery_code" => "密碼與備援碼" }.freeze

  private
    def ask_for_otp(user)
      destination = session[:return_to]
      reset_session
      session[:return_to] = destination
      session[:otp_user] = user.id
      session[:otp_at] = Time.current.to_i
      redirect_to new_admin_otp_challenge_path, status: :see_other
    end

    def otp_user
      return if session[:otp_user].blank? || session[:otp_at].to_i < OTP_WINDOW.ago.to_i

      User.active.find_by(id: session[:otp_user])
    end

    # 登入成功就換新的 session，之前別人塞進來的 session 編號不會被沿用
    def complete_sign_in(user, via:)
      destination = return_path
      reset_session
      start_admin_session(user)
      user.update_columns(last_sign_in_at: Time.current)
      audit("session.created", user, "方式" => SIGN_IN_LABELS.fetch(via))
      redirect_to destination, status: :see_other
    end
end
