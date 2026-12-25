class QuoteMailer < ApplicationMailer
  def issued
    @quote = params[:quote]
    @inquiry = @quote.inquiry
    @quote_url = quote_url(token: @quote.token)
    mail to: @inquiry.email, subject: "[#{store.name}]《#{@quote.product.title}》的報價"
  end
end
