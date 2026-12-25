module Admin
  class ProfilesController < BaseController
    open_to_staff
    before_action :load_sessions

    def show
    end

    # 改 Email 或密碼都要輸入目前的密碼；改完其他裝置會被登出
    def update
      attributes = params.expect(user: %i[name email_address password password_confirmation password_challenge])
      attributes.delete(:password) && attributes.delete(:password_confirmation) if attributes[:password].blank?
      sensitive = attributes[:password].present? || attributes[:email_address].to_s.strip.downcase != current_user.email_address
      attributes[:password_challenge] = attributes[:password_challenge].to_s
      attributes.delete(:password_challenge) unless sensitive

      if current_user.update(attributes)
        if sensitive
          current_user.admin_sessions.where.not(id: admin_session.id).destroy_all
          audit("password.changed", current_user)
        else
          audit("profile.updated", current_user)
        end
        redirect_to admin_profile_path, notice: sensitive ? "已更新，其他裝置都登出了" : "已更新", status: :see_other
      else
        render :show, status: :unprocessable_content
      end
    end

    private
      def load_sessions
        @sessions = current_user.admin_sessions.order(last_seen_at: :desc).select(&:usable?)
      end
  end
end
