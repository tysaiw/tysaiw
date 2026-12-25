module Payments
  # 為訂單建立一次付款，並向金流取得跳轉資訊
  class Start
    # 保留時間比金流的繳費期限多留一點，等通知送達
    GRACE = { "atm" => 3.hours, "barcode" => 3.days, "cvs" => 12.hours, "transfer" => 1.day }.freeze

    def self.call(...) = new(...).call

    def initialize(order:, choice:, base_url:)
      @order = order
      @choice = choice
      @base_url = base_url
    end

    def call
      payment = create_attempt
      redirect = @choice.provider.gateway.start(payment, CallbackUrls.for(payment, base_url: @base_url))
      PaymentEvent.record!(provider: payment.provider, kind: "request", payment:, outcome: "已導向付款頁", payload: redirect.fields)
      [ payment, redirect ]
    rescue Gateways::Error => error
      payment&.update!(status: "failed", failure_message: error.message.first(250))
      PaymentEvent.record!(provider: @choice.provider.code, kind: "request", payment:, outcome: error.message, payload: {})
      raise StartFailed, "#{@choice.provider_label}暫時無法建立付款，請稍後再試或換一種付款方式"
    end

    private
      def create_attempt
        @order.with_lock do
          raise StartFailed, "這張訂單已經不能付款了" unless @order.payable?

          attempt = @order.payments.size + 1
          @order.update!(reserved_until: [ @order.reserved_until, hold_until ].max)
          @order.payments.create!(
            provider: @choice.provider.code, payment_method: @choice.payment_method, amount: @order.total,
            test_mode: @choice.provider.test_mode?, pay_before: deadline,
            merchant_trade_no: "#{@order.number.delete("-")}#{format("%02d", attempt)}#{SecureRandom.alphanumeric(4).upcase}"
          )
        end
      end

      def deadline
        @deadline ||= @choice.offline? ? (Time.zone.today + hold_days).end_of_day : settings.instant_hold_minutes.minutes.from_now
      end

      def hold_until
        @choice.offline? ? deadline + GRACE.fetch(@choice.payment_method) : deadline
      end

      # 訂單含原作時縮短保留天數，免得一張沒付款的單把唯一一件作品卡住好幾天
      def hold_days
        @order.order_items.any? { |item| item.kind == "original" } ? settings.original_offline_hold_days : settings.offline_hold_days
      end

      def settings = StoreSetting.current
  end
end
