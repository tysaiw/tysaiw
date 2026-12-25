module Admin
  # 把店主帶去 Google 同意授權，再接回來。
  # state 防止別人把自己的授權塞進來；verifier（PKCE）讓授權碼外流也換不到權杖。
  class GoogleConnectionsController < BaseController
    permission :settings
    require_elevation only: :new
    before_action { @integration = Integration.for("google") }
    rate_limit to: 20, within: 10.minutes, by: -> { "user-#{current_user&.id}" },
      with: -> { redirect_to admin_integrations_path, alert: "動作太頻繁了，請過幾分鐘再試", status: :see_other }

    def new
      return back(alert: "先填用戶端 ID 與密鑰") if @integration.credentials.values_at("client_id", "client_secret").any?(&:blank?)

      session[:google_state] = SecureRandom.urlsafe_base64(32)
      session[:google_verifier] = SecureRandom.urlsafe_base64(64)
      url = authorization.url(redirect_uri: admin_google_callback_url, state: session[:google_state], verifier: session[:google_verifier])
      redirect_to url, allow_other_host: true, status: :see_other
    end

    def create
      state, verifier = session.delete(:google_state), session.delete(:google_verifier)
      return back(alert: "這次的授權已經過期，請再按一次連接") unless state.present? && ActiveSupport::SecurityUtils.secure_compare(state, params[:state].to_s)
      return back(alert: params[:error] == "access_denied" ? "你在 Google 那邊按了取消，沒有連接" : "Google 沒有完成授權，請再試一次") if params[:code].blank?

      authorization.exchange!(code: params[:code].to_s, redirect_uri: admin_google_callback_url, verifier:)
      audit("integration.updated", @integration, "動作" => "連接帳號")
      discovery = Analytics::Discover.new(@integration, host: request.host).call
      Analytics::SyncJob.perform_later("google") if @integration.ready?
      back(discovery.problems.any? ? { alert: "已連接 Google，但是有問題。#{discovery.problems}" } : { notice: "已連接 Google。找到 #{discovery.summary.presence || "0 個資源"}" })
    rescue Analytics::Error => error
      back(alert: error.message)
    end

    private
      def authorization = @authorization ||= Analytics::Google::Authorization.new(@integration)
      def back(flash) = redirect_to(edit_admin_integration_path(@integration), flash.merge(status: :see_other))
  end
end
