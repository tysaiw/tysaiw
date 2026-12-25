module Admin
  # 每次發佈都會留一份，可以還原成草稿再發佈
  class ThemeVersionsController < BaseController
    permission :design
    before_action { @theme = Theme.find(params[:theme_id]) }

    def index
      @versions = @theme.theme_versions.includes(:user).select(:id, :theme_id, :user_id, :note, :created_at)
    end

    def restore
      version = @theme.theme_versions.find(params[:id])
      @theme.restore!(version)
      audit("theme.restored", @theme, "版本時間" => version.created_at.in_time_zone.strftime("%Y/%m/%d %H:%M"))
      redirect_to editor_admin_theme_path(@theme), status: :see_other
    end
  end
end
