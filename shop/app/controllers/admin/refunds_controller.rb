module Admin
  class RefundsController < BaseController
    permission :refunds
    require_elevation

    def create
      order = Order.find_by!(number: params[:order_number])
      payment = order.payments.find(params[:payment_id])
      refund = Orders::RefundPayment.call(payment:, amount: params[:amount].to_s.delete(",").to_i, reason: params[:reason],
        restock: params[:restock] == "1", manual: params[:manual] == "1" || !payment.refundable_online?, user: current_user)
      audit("refund.created", order, "金額" => refund.amount, "結果" => refund.status_label)
      redirect_to admin_order_path(order), message_for(refund).merge(status: :see_other)
    rescue Orders::RefundPayment::NotAllowed => error
      redirect_to admin_order_path(order), alert: error.message, status: :see_other
    end

    # 金流沒有明確答案的退款，到金流後台確認後回來標記
    def resolve
      refund = Refund.where(status: "unknown").find(params[:id])
      Orders::RefundPayment.resolve(refund, succeeded: params[:succeeded] == "1", user: current_user)
      audit("refund.resolved", refund.order, "結果" => refund.reload.status_label)
      redirect_to admin_order_path(refund.order), notice: "已更新退款結果", status: :see_other
    end

    private
      def message_for(refund)
        case refund.status
        when "succeeded" then { notice: "已退款 #{helpers.money(refund.amount)}，並寄信通知顧客" }
        when "unknown" then { alert: "金流沒有回覆結果。請到金流後台確認這筆有沒有退成功，再回來標記，先不要重複退款" }
        else { alert: "退款沒有成功：#{refund.failure_message}" }
        end
      end
  end
end
