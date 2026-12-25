module Admin
  # 與金流往來的每一筆紀錄，敏感欄位在寫入時就遮住了
  class PaymentEventsController < BaseController
    permission :payments

    def index
      scope = PaymentEvent.recent.includes(payment: :order)
      scope = scope.where(provider: params[:provider]) if Gateways.codes.include?(params[:provider])
      scope = scope.where(kind: params[:kind]) if PaymentEvent::KINDS.key?(params[:kind])
      scope = scope.where(verified: false) if params[:problem] == "signature"
      scope = scope.joins(payment: :order).where(orders: { number: params[:order] }) if params[:order].present?
      @page = paginate(scope, per_page: 60)
    end

    def show
      @event = PaymentEvent.includes(payment: :order).find(params[:id])
    end
  end
end
