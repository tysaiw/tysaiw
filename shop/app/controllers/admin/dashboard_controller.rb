module Admin
  class DashboardController < BaseController
    open_to_staff

    def show
      @checklist = SetupChecklist.new(user: current_user) if can_open?(:settings)
      return unless can_open?(:orders)

      @waiting = {
        to_ship: Order.real.to_ship.count, attention: Order.needs_attention.count, inquiries: Inquiry.open.count,
        refunds: Refund.where(status: "unknown").count, awaiting: Order.real.awaiting_payment.count
      }
      @recent = Order.real.recent.includes(:order_items, :payments).limit(8)
      @today = summary(Time.current.beginning_of_day..)
      @week = summary(6.days.ago.beginning_of_day..)
    end

    private
      def can_open?(permission) = current_user.can?(permission)

      # 以付款時間計算，扣掉已退款
      def summary(range)
        count, revenue = Order.real.paid.where(paid_at: range).pick(Arel.sql("COUNT(*)"), Arel.sql("COALESCE(SUM(total - refunded_total), 0)"))
        { count:, revenue: revenue.to_i }
      end
  end
end
