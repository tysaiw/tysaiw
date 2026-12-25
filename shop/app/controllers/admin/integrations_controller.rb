module Admin
  # Google 與 Meta 的數據串接。憑證存進去之後不再顯示，留空代表不變更
  class IntegrationsController < BaseController
    permission :settings
    require_elevation except: :index
    before_action :load_integration, except: :index
    rate_limit to: 20, within: 10.minutes, only: %i[check sync update], by: -> { "user-#{current_user&.id}" },
      with: -> { redirect_to admin_integrations_path, alert: "動作太頻繁了，請過幾分鐘再試", status: :see_other }

    STORE_FIELDS = { "google" => %i[ga4_measurement_id google_site_verification], "meta" => %i[meta_pixel_id] }.freeze

    def index
      @integrations = Integration::CODES.map { |code| Integration.for(code) }
    end

    def edit
    end

    def update
      previous = @integration.targets
      @integration.credentials = @integration.credentials.merge(new_credentials)
      @integration.config = @integration.config.merge(new_config)
      @store.assign_attributes(params.fetch(:store, {}).permit(*STORE_FIELDS.fetch(@integration.code)))
      # 任一邊不合格就都不存，錯誤一起列出來
      return render(:edit, status: :unprocessable_content) unless [ @integration, @store ].map(&:valid?).all?

      ApplicationRecord.transaction { [ @integration, @store ].each(&:save!) }
      audit("integration.updated", @integration)
      changed = previous != @integration.targets
      discovery = discover if @integration.connected? && (changed || params[:connect])
      Analytics::SyncJob.perform_later(@integration.code) if @integration.ready? && previous != @integration.targets
      finish(discovery, "已儲存")
    end

    # 重新讀取可以選的資源，順便確認授權還有效
    def check
      return redirect_to(edit_admin_integration_path(@integration), alert: "還沒連接", status: :see_other) unless @integration.connected?

      discovery = discover
      audit("integration.checked", @integration, "結果" => discovery.problems.none? ? "成功" : "失敗")
      finish(discovery, "連線正常")
    end

    def sync
      return redirect_to(edit_admin_integration_path(@integration), alert: "先連接並選好資源，才能更新數據", status: :see_other) unless @integration.ready?

      Analytics::SyncJob.perform_later(@integration.code)
      audit("integration.synced", @integration)
      redirect_to edit_admin_integration_path(@integration), notice: "開始更新了，通常一分鐘內會好", status: :see_other
    end

    def destroy
      @integration.disconnect!
      audit("integration.removed", @integration)
      redirect_to admin_integrations_path, notice: "已中斷 #{@integration.label} 的連接", status: :see_other
    end

    private
      def load_integration
        raise ActiveRecord::RecordNotFound unless Integration::CODES.include?(params[:code])

        @integration = Integration.for(params[:code])
        @store = StoreSetting.current
      end

      def new_credentials
        given = params.fetch(:credentials, {}).permit(:client_id, :client_secret, :measurement_secret, :access_token).to_h.transform_values(&:strip).compact_blank
        # 換了用戶端，舊的授權就不能用了
        given["refresh_token"] = nil if given["client_id"].present? && given["client_id"] != @integration.credentials["client_id"]
        given
      end

      def new_config
        given = params.fetch(:config, {}).permit(:ga4_property, :search_site, :ad_account, :send_purchases, :test_event_code).to_h.transform_values(&:strip)
        given["ga4_property"] = "properties/#{given["ga4_property"]}" if given["ga4_property"].to_s.match?(/\A\d+\z/)
        given["ad_account"] = "act_#{given["ad_account"]}" if given["ad_account"].to_s.match?(/\A\d+\z/)
        given["send_purchases"] = given["send_purchases"] == "1" if given.key?("send_purchases")
        given["test_event_code"] = given["test_event_code"].gsub(/[^A-Za-z0-9]/, "").first(20) if given.key?("test_event_code")
        given
      end

      def discover = Analytics::Discover.new(@integration, host: request.host).call

      def finish(discovery, message)
        found = discovery&.summary
        flash = discovery&.problems&.any? ? { alert: discovery.problems.to_s } : { notice: [ message, ("找到 #{found}" if found.present?) ].compact.join("。") }
        redirect_to edit_admin_integration_path(@integration), flash.merge(status: :see_other)
      end
  end
end
