module Admin
  class OrdersController < BaseController
    permission :orders
    before_action :load_order, except: %i[index export]
    rescue_from(Date::Error) { redirect_to admin_orders_path, alert: "日期格式不正確", status: :see_other }
    require_elevation only: :export
    rate_limit to: 10, within: 5.minutes, only: :query_payments, name: "query", by: -> { "query-#{params[:number]}" }, with: -> { redirect_back_or_to admin_orders_path, alert: "問太多次了，請過幾分鐘再試。金流會封鎖過於頻繁的查詢", status: :see_other }
    rate_limit to: 20, within: 1.hour, only: :resend_link, name: "resend", by: -> { "resend-#{params[:number]}" }, with: -> { redirect_back_or_to admin_orders_path, alert: "這張訂單重寄太多次了，請晚點再試", status: :see_other }

    FILTERS = { "" => "全部", "to_ship" => "待出貨", "awaiting" => "待付款", "attention" => "要注意", "shipped" => "已出貨", "cancelled" => "已取消", "test" => "測試" }.freeze

    def index
      @counts = { "to_ship" => Order.real.to_ship.count, "awaiting" => Order.real.awaiting_payment.count, "attention" => Order.needs_attention.count, "test" => Order.where(test: true).count }
      @page = paginate(filtered.search(params[:q]).recent.includes(:order_items, :payments))
    end

    def export
      scope = filtered.recent
      scope = scope.where(created_at: day(params[:from]).beginning_of_day..) if day(params[:from])
      scope = scope.where(created_at: ..day(params[:to]).end_of_day) if day(params[:to])
      audit("order.exported", nil, "筆數" => scope.count, "起" => params[:from].to_s.first(10), "迄" => params[:to].to_s.first(10))
      send_data Orders::Export.new(scope).to_csv, filename: "orders-#{Time.zone.today.strftime("%Y%m%d")}.csv", type: "text/csv; charset=utf-8"
    end

    def show
      @refund_open = current_user.can?(:refunds) && admin_session.elevated?
    end

    # 內部備註與發票號碼
    def update
      @order.update!(params.expect(order: %i[internal_note invoice_number]))
      audit("order.updated", @order)
      redirect_to admin_order_path(@order), notice: "已儲存", status: :see_other
    end

    def ship
      result = Orders::Ship.call(@order, carrier: params[:carrier], number: params[:tracking_number], notify: params[:notify] == "1", user: current_user)
      audit(result == :shipped ? "order.shipped" : "order.tracking_updated", @order)
      redirect_to admin_order_path(@order), notice: result == :shipped ? "已標記出貨#{"並寄信通知顧客" if params[:notify] == "1"}" : "已更新物流資料", status: :see_other
    rescue Orders::Ship::NotAllowed => error
      refuse(error.message)
    end

    def deliver
      return refuse("要先出貨才能標記送達") unless @order.fulfillment_status == "shipped" && !@order.cancelled?

      @order.update!(fulfillment_status: "delivered", delivered_at: Time.current)
      @order.log!("delivered", "已送達")
      audit("order.delivered", @order)
      redirect_to admin_order_path(@order), notice: "已標記送達", status: :see_other
    end

    def cancel
      return refuse("已付款的訂單要用退款處理") unless Orders::Cancel.call(@order, reason: params[:reason] == "customer" ? "customer" : "store", user: current_user)

      audit("order.cancelled", @order)
      redirect_to admin_order_path(@order), notice: "已取消訂單，庫存放回架上了", status: :see_other
    end

    def mark_paid
      Orders::MarkPaid.call(@order, amount: params[:amount].to_s.delete(",").to_i, note: params[:note], user: current_user)
      audit("order.marked_paid", @order, "金額" => @order.total)
      redirect_to admin_order_path(@order), notice: "已登記收款，並寄信通知顧客", status: :see_other
    rescue Orders::MarkPaid::NotAllowed => error
      refuse(error.message)
    end

    # 顧客說付了款、訂單卻還是待付款時，直接去問金流
    def query_payments
      pending = @order.payments.reject { |payment| payment.provider.in?(%w[manual bank_transfer]) || !payment.status.in?(%w[pending awaiting]) }
      answered = pending.map { |payment| Payments::Reconcile.call(payment) }
      if @order.reload.paid? then flash[:notice] = "金流回覆已付款，訂單更新了"
      elsif answered.any? && answered.all? then flash[:notice] = "已經問過金流，目前還沒有收到款項"
      else flash[:alert] = "金流沒有回覆，請稍後再試，或到金流後台查詢"
      end
      redirect_to admin_order_path(@order), status: :see_other
    end

    def resend_link
      OrderMailer.with(order: @order).access_link.deliver_later
      @order.log!("mail", "重寄訂單連結給顧客")
      audit("order.link_resent", @order)
      redirect_to admin_order_path(@order), notice: "已把訂單連結寄給顧客", status: :see_other
    end

    def resolve_attention
      @order.log!("attention", "已處理：#{@order.attention_reason}")
      @order.update!(attention_reason: nil)
      audit("order.attention_resolved", @order)
      redirect_to admin_order_path(@order), notice: "已移除提醒", status: :see_other
    end

    private
      def load_order = @order = Order.includes(:order_items, :payments, :refunds, order_events: :user).find_by!(number: params[:number])

      def filtered
        case params[:status]
        when "to_ship" then Order.real.to_ship
        when "awaiting" then Order.real.awaiting_payment
        when "attention" then Order.needs_attention
        when "shipped" then Order.real.shipped
        when "cancelled" then Order.real.cancelled
        when "test" then Order.where(test: true)
        else params[:q].present? ? Order.all : Order.real
        end
      end

      def day(value) = (Date.iso8601(value) if value.present?)
      def refuse(message) = redirect_to(admin_order_path(@order), alert: message, status: :see_other)
  end
end
