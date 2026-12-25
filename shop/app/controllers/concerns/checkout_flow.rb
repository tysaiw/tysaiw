# 購物車結帳與報價付款共用的流程：驗證表單 → 建立訂單並保留庫存 → 帶去付款
module CheckoutFlow
  extend ActiveSupport::Concern

  private
    def build_checkout_form(source, attributes = {})
      CheckoutForm.new(attributes).tap do |form|
        form.source = source
        form.staff = staff?
      end
    end

    def checkout_params
      params.fetch(:checkout_form, {}).permit(*CheckoutForm.attribute_names)
    end

    def place_and_pay(source, view:)
      @form = build_checkout_form(source, checkout_params)
      return render(view, status: :unprocessable_content) unless @form.valid?

      order = Orders::Place.call(source:, form: @form, attribution: order_attribution, client_ip: request.remote_ip, user_agent: request.user_agent)
      grant_order_access(order)
      send_to_gateway(order, @form.choice)
    rescue Orders::TotalChanged
      @form.expected_total = nil
      @notice = "價格或運費剛剛有變動，請確認新的金額後再送出一次。"
      render view, status: :unprocessable_content
    rescue Inventory::InsufficientStock => error
      source.reload
      @notice = "來不及了，庫存剛剛有變動：#{error.message}。"
      render view, status: :unprocessable_content
    end

    def send_to_gateway(order, choice)
      payment, @redirect = Payments::Start.call(order:, choice:, base_url: request.base_url)
      OrderMailer.with(payment:).payment_instructions.deliver_later if payment.provider == "bank_transfer"
      @order = order
      response.headers["Cache-Control"] = "no-store"
      render "storefront/payment_redirect", layout: "bare"
    rescue Payments::StartFailed => error
      redirect_to order_path(order), alert: error.message, status: :see_other
    end
end
