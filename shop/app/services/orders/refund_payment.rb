module Orders
  # 退款。先在資料庫佔住額度再呼叫金流，兩個人同時按也不會退兩次。
  # 金流沒有給明確答案時標成「結果不明」並繼續佔住額度，等人確認。
  class RefundPayment
    class NotAllowed < StandardError; end

    def self.call(...) = new(...).call

    # 金流沒回覆的退款，由人到金流後台確認後標記結果
    def self.resolve(refund, succeeded:, user:)
      service = new(payment: refund.payment, amount: refund.amount, reason: refund.reason, restock: refund.restock, manual: refund.manual, user:)
      return service.send(:complete, refund, Gateways::RefundResult.new(note: "人工確認")) if succeeded

      refund.update!(status: "failed", failure_message: "人工確認沒有退款")
      refund.order.log!("refund", "確認退款 #{refund.amount} 元沒有成功", user:)
      refund
    end

    def initialize(payment:, amount:, reason:, restock:, manual:, user:)
      @payment = payment
      @order = payment.order
      @amount = amount
      @reason = reason.to_s.strip.first(200)
      @restock = restock
      @manual = manual
      @user = user
    end

    def call
      refund = reserve_amount
      result = @manual ? Gateways::RefundResult.new(note: "人工登記") : @payment.gateway.refund(@payment, @amount)
      complete(refund, result)
    rescue Gateways::OutcomeUnknown => error
      refund.update!(status: "unknown", failure_message: error.message.first(250))
      record("結果不明：#{error.message}")
      @order.flag!("退款 #{@amount} 元沒有得到金流回覆，請到金流後台確認是否已退")
      refund
    rescue Gateways::Error => error
      refund.update!(status: "failed", failure_message: error.message.first(250))
      record(error.message)
      refund
    end

    private
      def reserve_amount
        @order.with_lock do
          @payment.reload
          raise NotAllowed, "這筆付款還沒完成，不能退款" unless @payment.paid?
          raise NotAllowed, "退款金額必須大於 0" unless @amount.positive?
          raise NotAllowed, "最多只能退 #{@payment.refundable_amount} 元" if @amount > @payment.refundable_amount

          @order.refunds.create!(payment: @payment, amount: @amount, reason: @reason, restock: @restock, manual: @manual, user: @user)
        end
      end

      def complete(refund, result)
        @order.with_lock do
          @payment.reload
          refund.update!(status: "succeeded", provider_ref: result.reference)
          @payment.update!(refunded_amount: @payment.refunded_amount + @amount)
          @order.sync_refund_status!
          Inventory::Ledger.restock!(@order, user: @user) if @restock
          @order.log!("refund", "退款 #{@amount} 元#{"（人工登記）" if @manual}#{"：#{@reason}" if @reason.present?}", user: @user)
        end
        record("成功#{" #{result.note}" if result.note.present?}")
        OrderMailer.with(refund:).refunded.deliver_later
        refund
      end

      def record(outcome)
        PaymentEvent.record!(provider: @payment.provider, kind: "refund", payment: @payment, outcome:, payload: { amount: @amount, manual: @manual })
      end
  end
end
