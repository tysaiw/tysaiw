module Admin
  class QuotesController < BaseController
    permission :orders

    def create
      @inquiry = Inquiry.find(params[:inquiry_id])
      return redirect_to(admin_inquiry_path(@inquiry), alert: "這件商品已經刪除，不能報價", status: :see_other) unless @inquiry.product

      attributes = params.expect(quote: %i[variant_id price shipping_fee message expires_at])
      variant = @inquiry.product.variants.find(attributes.delete(:variant_id))
      @quote = @inquiry.quotes.build(attributes.merge(variant:, expires_at: end_of(attributes[:expires_at]), created_by: current_user))
      if @quote.save
        @inquiry.update!(status: "quoted")
        QuoteMailer.with(quote: @quote).issued.deliver_later
        audit("quote.created", @inquiry.product, "金額" => @quote.price)
        redirect_to admin_inquiry_path(@inquiry), notice: "報價已寄給#{@inquiry.name}", status: :see_other
      else
        render "admin/inquiries/show", status: :unprocessable_content
      end
    end

    def destroy
      quote = Quote.where(revoked_at: nil).find(params[:id])
      return redirect_back_or_to(admin_inquiries_path, alert: "顧客已經用這份報價下單，請到訂單處理", status: :see_other) if quote.active_order

      quote.update!(revoked_at: Time.current)
      audit("quote.revoked", quote.product, "金額" => quote.price)
      redirect_back_or_to admin_inquiries_path, notice: "已撤回報價，連結失效了", status: :see_other
    end

    private
      # 期限算到選的那一天結束
      def end_of(date)
        Date.iso8601(date.to_s).end_of_day
      rescue Date::Error
        nil
      end
  end
end
