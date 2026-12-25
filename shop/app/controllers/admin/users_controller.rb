module Admin
  class UsersController < BaseController
    permission :users
    require_elevation
    before_action :load_user, only: %i[edit update destroy reset_two_factor]

    def index
      @users = User.order(active: :desc, id: :asc)
    end

    def new
      @user = User.new(role: "editor")
    end

    def create
      @user = User.new(params.expect(user: %i[name email_address role password]))
      if @user.save
        audit("user.created", @user, "角色" => @user.role_label)
        redirect_to admin_users_path, notice: "已新增#{@user.name}。請把密碼用安全的方式交給本人，並請對方登入後馬上改掉", status: :see_other
      else
        render :new, status: :unprocessable_content
      end
    end

    def edit
    end

    # 改角色、停用或重設密碼之後，那個人所有裝置都會登出
    def update
      attributes = params.expect(user: %i[name email_address role password active])
      attributes.delete(:password) if attributes[:password].blank?
      return refuse("不能停用自己，也不能改自己的角色") if @user == current_user && (attributes[:active] == "0" || attributes[:role].to_s != @user.role)

      if @user.update(attributes)
        sensitive = @user.saved_changes.keys & %w[role active password_digest email_address]
        @user.admin_sessions.where.not(id: admin_session.id).destroy_all if sensitive.any?
        audit("user.updated", @user, "角色" => @user.role_label, "啟用" => @user.active? ? "是" : "否", "重設密碼" => sensitive.include?("password_digest") ? "是" : "否")
        redirect_to admin_users_path, notice: "已更新#{@user.name}", status: :see_other
      else
        render :edit, status: :unprocessable_content
      end
    end

    def destroy
      return refuse("不能刪除自己") if @user == current_user

      if @user.destroy
        audit("user.deleted", @user)
        redirect_to admin_users_path, notice: "已刪除#{@user.name}，操作紀錄會保留", status: :see_other
      else
        refuse(@user.errors.full_messages.first)
      end
    end

    # 手機遺失又沒有備援碼時使用。下次登入要重新設定
    def reset_two_factor
      @user.disable_two_factor!
      @user.admin_sessions.where.not(id: admin_session.id).destroy_all
      audit("two_factor.reset", @user)
      redirect_to admin_users_path, notice: "已重設#{@user.name}的兩步驟驗證，下次登入要重新設定", status: :see_other
    end

    private
      def load_user = @user = User.find(params[:id])
      def refuse(message) = redirect_to(admin_users_path, alert: message, status: :see_other)
  end
end
