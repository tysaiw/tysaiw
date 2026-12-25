module Orders
  # 付款成功後的對外動作：寄信給顧客與店家、回傳轉換給 Meta
  class PaidJob < ApplicationJob
    def perform(order_id)
      order = Order.find(order_id)
      OrderMailer.with(order:).paid.deliver_later
      StoreMailer.with(order:).new_order.deliver_later
      Analytics::PurchaseEventJob.perform_later(order.id) unless order.test?
    end
  end
end
