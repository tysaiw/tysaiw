# 寄給店家的通知。信裡不放顧客的完整個資，要看細節請登入後台。
class StoreMailer < ApplicationMailer
  def new_order
    @order = params[:order]
    deliver_to_store "新訂單 #{@order.number}"
  end

  def new_inquiry
    @inquiry = params[:inquiry]
    deliver_to_store "新詢價：#{@inquiry.product_title}"
  end

  private
    def deliver_to_store(subject)
      return if store.contact_email.blank?

      mail to: store.contact_email, subject: "[#{store.name}] #{subject}", reply_to: nil
    end
end
