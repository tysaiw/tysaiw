module Storefront
  # 報價連結。網址本身就是憑證，所以不載入第三方程式，也不讓網址隨 Referer 外流。
  # 用 strict-origin 而不用 no-referrer：後者會讓瀏覽器送出 Origin: null，表單會被 CSRF 檢查擋掉。
  class QuotesController < BaseController
    include CheckoutFlow

    layout "checkout"
    without_tracking
    skip_before_action :remember_visit_source, raise: false
    rate_limit to: 12, within: 10.minutes, only: :create, with: :too_many_requests
    before_action :load_quote

    def show
      @form = build_checkout_form(@quote, customer_defaults)
    end

    def create
      place_and_pay(@quote, view: :show)
    rescue Orders::NothingToBuy
      redirect_to quote_path(token: @quote.token), alert: "這份報價已經不能付款了", status: :see_other
    end

    private
      def load_quote
        response.headers["Referrer-Policy"] = "strict-origin"
        response.headers["Cache-Control"] = "no-store"
        @quote = Quote.find_by!(token: params[:token].to_s)
      end

      def customer_defaults
        inquiry = @quote.inquiry
        inquiry ? { customer_name: inquiry.name, email: inquiry.email, phone: inquiry.phone } : {}
      end
  end
end
