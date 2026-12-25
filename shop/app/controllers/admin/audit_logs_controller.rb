module Admin
  class AuditLogsController < BaseController
    permission :audit

    # 依主題篩選：值是動作代號的開頭
    TOPICS = { "" => "全部", "session,elevation,two_factor,password" => "登入與帳號", "product,collection,inventory,media" => "商品與庫存", "order,refund,inquiry,quote" => "訂單與退款",
      "theme,menu,page" => "賣場外觀", "payment_provider,settings,shipping_method,integration,user" => "設定" }.freeze

    def index
      scope = AuditLog.recent
      if params[:topic].present? && TOPICS.key?(params[:topic])
        prefixes = params[:topic].split(",")
        scope = scope.where(action: AuditLog::ACTIONS.keys.select { |action| prefixes.include?(action.split(".").first) })
      end
      scope = scope.where(user_id: params[:user_id]) if params[:user_id].present?
      @page = paginate(scope, per_page: 60)
      @people = User.order(:name).pluck(:name, :id)
    end
  end
end
