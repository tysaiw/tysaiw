module Storefront
  class InquiriesController < BaseController
    rate_limit to: 5, within: 10.minutes, only: :create, with: :too_many_requests

    def create
      @product = Product.on_sale.find_by!(slug: params[:product_slug])
      @inquiry = @product.inquiries.build(inquiry_params.merge(product_title: @product.title, client_ip: request.remote_ip))

      # 這個欄位藏在畫面外，只有機器人會填
      return redirect_to(product_path(@product, sent: 1, anchor: "inquiry"), status: :see_other) if params[:website].present?

      if @inquiry.save
        StoreMailer.with(inquiry: @inquiry).new_inquiry.deliver_later
        redirect_to product_path(@product, sent: 1, anchor: "inquiry"), status: :see_other
      else
        response.status = :unprocessable_content
        render_template @product.artwork? ? "artwork" : "product", product: @product
      end
    end

    private
      def inquiry_params = params.expect(inquiry: %i[name email phone message])
  end
end
