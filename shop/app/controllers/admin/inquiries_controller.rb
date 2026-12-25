module Admin
  class InquiriesController < BaseController
    permission :orders
    before_action :load_inquiry, only: %i[show update]

    def index
      scope = Inquiry.recent.includes(product: { product_images: :media_asset })
      scope = scope.where(status: params[:status]) if Inquiry::STATUSES.key?(params[:status])
      @counts = Inquiry.group(:status).count.slice("open", "quoted")
      @page = paginate(scope)
    end

    def show
    end

    def update
      if @inquiry.update(params.expect(inquiry: %i[status internal_note]))
        audit("inquiry.updated", @inquiry, "狀態" => @inquiry.status_label)
        redirect_to admin_inquiry_path(@inquiry), notice: "已儲存", status: :see_other
      else
        render :show, status: :unprocessable_content
      end
    end

    private
      def load_inquiry = @inquiry = Inquiry.includes(quotes: [ :orders, :created_by, variant: :product ]).find(params[:id])
  end
end
