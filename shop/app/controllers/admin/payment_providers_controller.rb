module Admin
  # 金流設定。金鑰存進去之後就不會再完整顯示，留空代表不變更
  class PaymentProvidersController < BaseController
    permission :payments
    require_elevation except: :index
    before_action :load_provider, except: :index
    rate_limit to: 20, within: 10.minutes, only: %i[check update use_test_account], by: -> { "user-#{current_user&.id}" },
      with: -> { redirect_back_or_to admin_payment_providers_path, alert: "測試太多次了，請過幾分鐘再試。金流會封鎖過於頻繁的查詢", status: :see_other }

    def index
      PaymentProvider.ensure_all!
      @providers = PaymentProvider.ordered
    end

    def edit
    end

    # 存金鑰、付款方式與模式。按「儲存並測試連線」時會接著測試那一組金鑰
    def update
      given = params.fetch(:provider, {})
      @provider.modes.each { |test_mode| @provider.assign_credentials(credentials_from(given, test_mode), test_mode:) }
      @provider.enabled_methods = Array(given[:enabled_methods]).map(&:to_s)
      going_live = switch_mode(given)
      return render(:edit, status: :unprocessable_content) if going_live == :blocked

      if @provider.save
        audit("payment_provider.updated", @provider, "模式" => @provider.test_mode? ? "測試" : "正式", "啟用" => @provider.enabled? ? "是" : "否")
        tested = params[:check].presence_in(%w[test live])
        redirect_to edit_admin_payment_provider_path(@provider), message_after(tested).merge(status: :see_other)
      else
        render :edit, status: :unprocessable_content
      end
    end

    def check
      ok, message = Payments::Check.call(@provider, test_mode: params[:mode] != "live")
      audit("payment_provider.checked", @provider, "結果" => ok ? "成功" : "失敗")
      redirect_back_or_to edit_admin_payment_provider_path(@provider), (ok ? { notice: message } : { alert: message }).merge(status: :see_other)
    end

    # 填入官方公布的共用測試帳號，並立刻測試、啟用測試模式
    def use_test_account
      credentials = @provider.gateway_class.public_test_credentials
      return redirect_to(edit_admin_payment_provider_path(@provider), alert: "#{@provider.label}沒有公開的測試帳號", status: :see_other) unless credentials

      @provider.assign_credentials(credentials, test_mode: true)
      methods = @provider.enabled_methods.presence || @provider.gateway_class.payment_methods.keys
      # 已經在正式收款的話，只填金鑰，不動現在的模式
      @provider.assign_attributes(enabled: true, test_mode: true, enabled_methods: methods) unless @provider.state == :live
      @provider.save!
      audit("payment_provider.test_account", @provider)
      ok, message = Payments::Check.call(@provider, test_mode: true)
      redirect_to edit_admin_payment_provider_path(@provider), (ok ? { notice: "測試帳號可以用了，去前台試買一件吧" } : { alert: "測試帳號填好了，但是連線沒有成功：#{message}" }).merge(status: :see_other)
    end

    private
      def load_provider = @provider = PaymentProvider.find_by!(code: params[:code])

      def credentials_from(given, test_mode)
        given.fetch(test_mode ? :test : :live, {}).permit(*@provider.gateway_class.credential_fields.map(&:key)).to_h
      end

      # 切到正式模式之前先測試正式金鑰，不通就不切，免得客人結帳時才發現付不了款
      def switch_mode(given)
        target = given[:state].to_s
        @provider.enabled = target.in?(%w[testing live])
        wants_live = target == "live" || !@provider.modes.include?(true)
        return @provider.test_mode = true unless wants_live

        already_live = !@provider.test_mode_in_database && @provider.enabled_in_database && given[:live].to_h.values.all?(&:blank?)
        @provider.test_mode = false
        return if already_live || !@provider.enabled? || !@provider.configured?

        begin
          @provider.gateway(test_mode: false).check
        rescue Gateways::Error, OpenSSL::Cipher::CipherError, ArgumentError => error
          @provider.errors.add(:base, "正式金鑰沒有通過測試，所以還沒切到正式收款：#{error.message}")
          :blocked
        end
      end

      def message_after(tested)
        return { notice: "已儲存" } unless tested

        ok, message = Payments::Check.call(@provider, test_mode: tested == "test")
        ok ? { notice: "已儲存。#{message}" } : { alert: "已儲存，但是連線沒有成功：#{message}" }
      end
  end
end
