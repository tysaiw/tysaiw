require "test_helper"

class MailersTest < ActiveSupport::TestCase
  include ActionMailer::TestHelper

  setup do
    StoreSetting.current.update!(name: "測試商店", contact_email: "shop@example.com")
    @variant = create_shirt.variants.first
    stock_up(@variant, 5)
    @order = place_order(@variant, payment_choice: "bank_transfer:transfer")
  end

  test "每封顧客信都有網頁版與純文字版，並附上訂單連結" do
    payment, = start_payment(@order, choice: "bank_transfer:transfer")
    refund = @order.refunds.create!(payment:, amount: 100, manual: true)
    mails = [
      OrderMailer.with(payment:).payment_instructions, OrderMailer.with(order: @order).paid, OrderMailer.with(order: @order).shipped,
      OrderMailer.with(refund:).refunded, OrderMailer.with(order: @order).access_link
    ]
    mails.each do |mail|
      assert_equal [ @order.email ], mail.to
      assert_equal [ "shop@example.com" ], mail.reply_to
      assert_includes mail.html_part.decoded, "/o/#{@order.access_token}", mail.subject
      assert_includes mail.text_part.decoded.force_encoding("UTF-8"), "/o/#{@order.access_token}", mail.subject
    end
    assert_includes mails.first.text_part.decoded.force_encoding("UTF-8"), payment.virtual_account
  end

  test "繳費信依付款方式寫清楚要等多久" do
    order = place_order(@variant, payment_choice: "ecpay:barcode")
    { "ecpay:barcode" => "1 到 5 個工作天", "ecpay:cvs" => "最晚約一小時" }.each do |choice, expected|
      payment, = start_payment(order, choice:)
      mail = OrderMailer.with(payment:).payment_instructions
      [ mail.html_part, mail.text_part ].each { |part| assert_includes part.decoded.force_encoding("UTF-8"), expected }
      assert_includes mail.text_part.decoded.force_encoding("UTF-8"), choice.end_with?("barcode") ? "把三段條碼給店員刷" : "金額要完全一樣"
    end
  end

  test "逾期通知不附訂單連結以外的個資" do
    body = OrderMailer.with(order: @order).expired.text_part.decoded.force_encoding("UTF-8")
    assert_includes body, @order.number
    assert_not_includes body, @order.phone
  end

  test "給店家的信不放顧客聯絡方式" do
    inquiry = Inquiry.create!(product: @variant.product, product_title: "海", name: "王小明", email: "buyer@example.com", phone: "0912345678", message: "想看實品")
    [ StoreMailer.with(order: @order).new_order, StoreMailer.with(inquiry:).new_inquiry ].each do |mail|
      assert_equal [ "shop@example.com" ], mail.to
      body = mail.html_part.decoded.force_encoding("UTF-8")
      [ "王小明", "buyer@example.com", "0912345678", @order.customer_name, @order.phone, @order.email ].each { |secret| assert_not_includes body, secret }
    end
  end

  test "沒填店家信箱就不寄通知" do
    StoreSetting.current.update!(contact_email: "")
    assert_emails(0) { StoreMailer.with(order: @order).new_order.deliver_now }
  end

  test "報價信附上專屬連結，留言裡的標籤會被跳脫" do
    inquiry = Inquiry.create!(product: @variant.product, product_title: "海", name: "<b>王</b>", email: "buyer@example.com")
    quote = inquiry.quotes.create!(variant: @variant, price: 50_000, shipping_fee: 0, message: "<script>alert(1)</script>", expires_at: 3.days.from_now)
    html = QuoteMailer.with(quote:).issued.html_part.decoded.force_encoding("UTF-8")
    assert_includes html, "/q/#{quote.token}"
    assert_not_includes html, "<script>"
    assert_not_includes html, "<b>王"
  end
end
