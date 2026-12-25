module Payments
  # 把金流回報的結果套用到付款與訂單。
  #
  # 通知、顧客導回、主動查詢都走這裡，而且可能重複、同時、或順序顛倒地送達，
  # 所以整段在訂單鎖裡執行，已經付款的不會再處理一次。
  # 鎖的順序固定是訂單、付款、規格，其他流程也照這個順序。
  class Apply
    def self.call(...) = new(...).call

    def initialize(payment, result, user: nil)
      @payment = payment
      @result = result
      @user = user
    end

    # 回傳 :paid、:already_paid、:awaiting、:failed、:pending、:amount_mismatch、:simulated
    def call
      @payment.order.with_lock do
        @payment.reload
        next :already_paid if @payment.paid?

        case @result.outcome
        when :paid then settle
        when :awaiting then store_instructions
        when :failed then mark_failed
        else :pending
        end
      end
    end

    private
      def order = @payment.order

      def settle
        # 金額永遠跟自己存的比對，不相信回傳值以外的任何來源
        if @result.amount != @payment.amount
          order.flag!("#{@payment.provider_label}回報的金額 #{@result.amount} 與訂單 #{@payment.amount} 不符，尚未認列付款")
          return :amount_mismatch
        end
        # 正式模式下，金流後台的「模擬付款」不是真的收到錢
        if @result.simulated && !@payment.test_mode?
          order.log!("payment", "收到模擬付款通知，未認列")
          return :simulated
        end

        @payment.update!(
          status: "paid", paid_at: @result.paid_at || Time.current, simulated: @result.simulated,
          provider_trade_no: @result.provider_trade_no.presence || @payment.provider_trade_no,
          channel: @result.channel || @payment.channel, card_last4: @result.card_last4, auth_code: @result.auth_code,
          failure_code: nil, failure_message: nil, data: @payment.data.merge(@result.data)
        )
        settle_order
        :paid
      end

      def settle_order
        label = @payment.full_label("／")
        if order.paid?
          order.flag!("重複付款：#{label} 又收到 #{@payment.amount} 元，請退還其中一筆")
          return
        end

        revive = order.cancelled?
        in_stock = revive ? Inventory::Ledger.reclaim!(order) : Inventory::Ledger.commit!(order)
        order.update!(payment_status: "paid", paid_at: @payment.paid_at, test: @payment.test_mode?, reserved_until: nil,
          cancelled_at: nil, cancel_reason: nil)
        order.log!("paid", "#{label} 收到 #{@payment.amount} 元#{"（測試）" if @payment.test_mode?}", user: @user)
        order.flag!("訂單逾期後才收到款項，庫存已經不足，請聯絡顧客退款或補貨") if revive && in_stock == false
        order.quote&.inquiry&.update!(status: "won")

        order_id = order.id
        ActiveRecord.after_all_transactions_commit { Orders::PaidJob.perform_later(order_id) }
      end

      # 綠界會由伺服器和顧客的瀏覽器各送一次取號結果，第二次不用再寫紀錄和寄信
      def store_instructions
        return :awaiting if @payment.status == "awaiting" && @payment.virtual_account == @result.virtual_account && @payment.store_code == @result.store_code

        @payment.update!(
          status: "awaiting", provider_trade_no: @result.provider_trade_no.presence || @payment.provider_trade_no, channel: @result.channel,
          bank_code: @result.bank_code, virtual_account: @result.virtual_account, store_code: @result.store_code,
          pay_before: @result.pay_before || @payment.pay_before
        )
        order.log!("payment", "已取得#{@payment.method_label}繳費資訊")
        payment_id = @payment.id
        ActiveRecord.after_all_transactions_commit { OrderMailer.with(payment: Payment.find(payment_id)).payment_instructions.deliver_later }
        :awaiting
      end

      def mark_failed
        @payment.update!(status: "failed", failure_code: @result.failure_code.to_s.first(60).presence, failure_message: @result.failure_message.to_s.first(250))
        order.log!("payment", "#{@payment.provider_label} 付款失敗：#{@payment.failure_message}")
        :failed
      end
  end
end
