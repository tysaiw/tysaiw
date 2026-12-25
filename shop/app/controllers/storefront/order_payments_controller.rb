module Storefront
  # 還沒付款的訂單換一種方式再付一次
  class OrderPaymentsController < BaseController
    include CheckoutFlow

    skip_before_action :ensure_store_open
    rate_limit to: 10, within: 10.minutes, with: :too_many_requests

    def create
      order = accessible_order(params[:order_number]) or raise ActiveRecord::RecordNotFound
      choice = PaymentProvider.find_choice(params[:payment_choice].to_s, amount: order.total, staff: staff?, one_of_a_kind: order.one_of_a_kind?)
      return redirect_to(order_path(order), alert: "請選擇付款方式", status: :see_other) unless choice

      # 先確認上一次付款是不是其實已經成功，避免顧客重複付款
      order.payments.unsettled.each { |payment| Payments::Reconcile.call(payment) unless payment.offline? }
      return redirect_to(order_path(order, paid: 1), notice: "剛剛那筆付款已經成功了，不用再付一次。", status: :see_other) if order.reload.paid?

      send_to_gateway(order, choice)
    end
  end
end
