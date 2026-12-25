module Storefront
  class OrdersController < BaseController
    # 這一頁有收件地址。只有剛付完款那一次載入追蹤程式，用來記錄購買
    without_tracking unless: -> { params[:paid] == "1" }
    skip_before_action :ensure_store_open
    before_action :load_order
    rate_limit to: 60, within: 1.minute, only: :status, with: :too_many_requests

    def show
      @choices = @order.payable? ? PaymentProvider.choices(amount: @order.total, staff: staff?, one_of_a_kind: @order.one_of_a_kind?) : []
      # 購買事件只在剛付完款導回來時送一次；重新整理時由平台用訂單編號去重
      @purchase_event = params[:paid] == "1" && @order.paid? && !@order.test?
    end

    # 付款頁導回後，結果可能晚幾秒才到。前端每隔幾秒來問一次
    def status
      payment = @order.open_payment
      if !@order.paid? && payment && !payment.offline? && payment.last_queried_at.to_i < 20.seconds.ago.to_i && payment.created_at < 10.seconds.ago
        Payments::Reconcile.call(payment)
        @order.reload
      end
      render json: { state: @order.state, paid: @order.paid? }
    end

    private
      def load_order
        response.headers["Cache-Control"] = "no-store"
        @order = accessible_order(params[:number])
        redirect_to order_lookup_path(number: params[:number]), status: :see_other unless @order
      end
  end
end
