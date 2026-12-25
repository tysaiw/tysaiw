module Orders
  # 人工登記收款：匯款入帳、現場付款。走和金流通知一樣的流程，扣庫存與寄信都不會漏
  module MarkPaid
    class NotAllowed < StandardError; end

    module_function

    # 整段在訂單鎖裡，兩個人同時按也只會登記一次
    def call(order, amount:, user:, note: "")
      order.with_lock do
        raise NotAllowed, "這張訂單已經付款了" if order.paid?
        raise NotAllowed, "金額要和訂單總計 #{order.total} 元一致。收到的金額不同時，請先跟顧客確認" unless amount == order.total

        payment = transfer_waiting(order) || manual_payment(order)
        result = Gateways::Result.new(outcome: :paid, merchant_trade_no: payment.merchant_trade_no, amount:, paid_at: Time.current,
          data: { "note" => note.to_s.strip.first(200), "registered_by" => user.name })
        Payments::Apply.call(payment, result, user:)
        PaymentEvent.record!(provider: payment.provider, kind: "confirm", payment:, verified: true, outcome: "人工登記收款", payload: { amount: })
        payment
      end
    end

    def transfer_waiting(order) = order.payments.select { |payment| payment.provider == "bank_transfer" && !payment.paid? }.last

    def manual_payment(order)
      order.payments.create!(provider: "manual", payment_method: "manual", amount: order.total, test_mode: false,
        merchant_trade_no: "M#{order.number.delete("-")}#{SecureRandom.alphanumeric(4).upcase}")
    end
    private_class_method :transfer_waiting, :manual_payment
  end
end
