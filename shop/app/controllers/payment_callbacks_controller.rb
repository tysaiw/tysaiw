# 金流的回傳。沒有 CSRF 權杖可驗，身分完全靠各家的簽章：
# 簽章錯、金額不符、找不到付款，一律不動訂單，只留紀錄。
class PaymentCallbacksController < ApplicationController
  include OrderAccess

  skip_forgery_protection
  rate_limit to: 300, within: 1.minute, with: -> { head :too_many_requests }

  before_action { response.headers["Cache-Control"] = "no-store" }

  # 伺服器對伺服器的付款結果
  def notify
    handle_server_call("notify", :parse_notification)
  end

  # ATM、超商取號結果（綠界）
  def instructions
    handle_server_call("instructions", :parse_instructions)
  end

  # 顧客的瀏覽器帶著結果回來
  def return
    return confirm_line_pay if params[:provider] == "line_pay"

    bring_customer_back("return", :parse_notification)
  end

  def instructions_return
    bring_customer_back("instructions", :parse_instructions)
  end

  def cancel
    payment = line_pay_payment
    return redirect_to(root_path, status: :see_other) unless payment

    grant_order_access(payment.order)
    redirect_to order_path(payment.order), status: :see_other
  end

  private
    def handle_server_call(kind, parser)
      payment, result = verify(parser)
      outcome = Payments::Apply.call(payment, result)
      record(kind, payment:, verified: true, outcome:)
      acknowledge(true)
    rescue Gateways::InvalidSignature => error
      record(kind, verified: false, outcome: error.message)
      acknowledge(false, error.message)
    rescue ActiveRecord::RecordNotFound
      record(kind, verified: true, outcome: "找不到對應的付款")
      acknowledge(false, "Order Not Found")
    end

    def bring_customer_back(kind, parser)
      payment, result = verify(parser)
      outcome = Payments::Apply.call(payment, result)
      record(kind == "return" ? "return" : kind, payment:, verified: true, outcome:)
      grant_order_access(payment.order)
      redirect_to order_path(payment.order, **after_payment_params(outcome)), status: :see_other
    rescue Gateways::InvalidSignature => error
      record(kind, verified: false, outcome: error.message)
      redirect_to order_lookup_path, status: :see_other
    rescue ActiveRecord::RecordNotFound
      redirect_to order_lookup_path, status: :see_other
    end

    # LINE Pay 只帶回交易編號。要用自己存的金額去 confirm，才會真的扣款
    def confirm_line_pay
      payment = line_pay_payment
      return redirect_to(order_lookup_path, status: :see_other) unless payment

      order = payment.order
      grant_order_access(order)
      # 訂單已經取消就不要再扣款了
      return redirect_to(order_path(order), status: :see_other) if order.cancelled? || order.paid?

      outcome = Payments::Apply.call(payment, payment.gateway.confirm(payment))
      record("confirm", payment:, verified: true, outcome:)
      redirect_to order_path(order, **after_payment_params(outcome)), status: :see_other
    rescue Gateways::Error => error
      record("confirm", payment:, outcome: error.message)
      redirect_to order_path(order), status: :see_other
    end

    def line_pay_payment
      return unless params[:provider] == "line_pay"

      Payment.includes(:order).find_by(provider: "line_pay", provider_trade_no: params[:transactionId].to_s, merchant_trade_no: params[:orderId].to_s)
    end

    # 測試模式的金鑰是公開的，所以用測試金鑰簽的通知只能對到測試付款，
    # 反過來也一樣。少了這個比對，任何人都能偽造通知讓正式訂單變成已付款。
    def verify(parser)
      provider = PaymentProvider.find_by!(code: params[:provider])
      # LINE Pay 沒有伺服器通知
      raise ActiveRecord::RecordNotFound unless provider.gateway_class.method_defined?(parser)

      fields = request.request_parameters.to_h.transform_values(&:to_s)
      failure = nil
      [ provider.test_mode?, !provider.test_mode? ].each do |test_mode|
        next unless provider.configured?(test_mode:)

        result = provider.gateway(test_mode:).public_send(parser, fields)
        return [ Payment.find_by!(provider: provider.code, merchant_trade_no: result.merchant_trade_no.to_s, test_mode:), result ]
      rescue Gateways::InvalidSignature => error
        failure = error
      end
      raise failure || Gateways::InvalidSignature.new("這個金流還沒設定金鑰")
    end

    def after_payment_params(outcome) = outcome.in?(%i[paid already_paid]) ? { paid: 1 } : {}

    def record(kind, outcome:, payment: nil, verified: nil)
      PaymentEvent.record!(provider: params[:provider], kind:, payment:, verified:, outcome:, payload: request.request_parameters.presence || request.query_parameters)
    end

    # 綠界規定成功時只能回「1|OK」這四個字元，多一個空白都會重送
    def acknowledge(success, message = nil)
      return render(plain: success ? "1|OK" : "0|#{message.to_s.first(60)}") if params[:provider] == "ecpay"

      success ? head(:ok) : head(:bad_request)
    end
end
