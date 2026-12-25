module Admin
  # 登出自己的其他裝置
  class AdminSessionsController < BaseController
    open_to_staff

    def destroy
      target = current_user.admin_sessions.find(params[:id])
      target.destroy
      audit("session.revoked", current_user)
      redirect_to admin_profile_path, notice: "已登出那台裝置", status: :see_other
    end
  end
end
