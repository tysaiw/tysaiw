class OrderMailer < ApplicationMailer
  before_action :load_order

  def payment_instructions
    mail to: @order.email, subject: "[#{store.name}] 訂單 #{@order.number} 的繳費資訊"
  end

  def paid
    mail to: @order.email, subject: "[#{store.name}] 已收到訂單 #{@order.number} 的款項"
  end

  def shipped
    mail to: @order.email, subject: "[#{store.name}] 訂單 #{@order.number} 已出貨"
  end

  def refunded
    @refund = params[:refund]
    mail to: @order.email, subject: "[#{store.name}] 訂單 #{@order.number} 已退款"
  end

  def expired
    mail to: @order.email, subject: "[#{store.name}] 訂單 #{@order.number} 已逾期取消"
  end

  def access_link
    mail to: @order.email, subject: "[#{store.name}] 訂單 #{@order.number} 的查詢連結"
  end

  private
    def load_order
      @payment = params[:payment]
      @order = params[:order] || @payment&.order || params[:refund]&.order
      @order_url = order_access_url(token: @order.access_token)
    end
end
