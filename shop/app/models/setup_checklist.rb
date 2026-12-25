# 開店前要完成的事。總覽頁會列出還沒做的，全部完成後就不再顯示
class SetupChecklist
  Item = Data.define(:key, :title, :hint, :path, :done)

  def initialize(user:, routes: Rails.application.routes.url_helpers)
    @user = user
    @routes = routes
    @store = StoreSetting.current
  end

  def items
    @items ||= [
      item(:store, "填店家聯絡資料", "金流審核會看網站上有沒有電話、地址與信箱", @routes.admin_settings_path, @store.contact_email.present? && @store.contact_phone.present?),
      item(:products, "上架第一件商品", "先放一件也行，用來測試整個購買流程", @routes.admin_products_path, Product.on_sale.exists?),
      item(:payments, payment_title, payment_hint, @routes.admin_payment_providers_path, live_payment?),
      item(:shipping, "確認配送方式與運費", "賣原作的話，要有一種能送作品的方式", @routes.admin_shipping_methods_path, shipping_ready?),
      item(:mail, "設定寄信", "在主機設定 SMTP_ADDRESS 等環境變數。沒設定的話，訂單通知與繳費資訊都寄不出去", nil, mail_ready?),
      item(:two_factor, "幫自己的帳號開兩步驟驗證", "密碼外洩時，別人也進不來", @routes.admin_two_factor_path, @user.two_factor?)
    ]
  end

  def remaining = items.reject(&:done)
  def complete? = remaining.empty?

  private
    def item(key, title, hint, path, done) = Item.new(key:, title:, hint:, path:, done:)

    def ready_providers = @ready_providers ||= PaymentProvider.where(enabled: true).select(&:configured?)
    def live_payment? = ready_providers.any? { |provider| !provider.test_mode? }
    def payment_title = ready_providers.any? ? "把金流切到正式模式" : "串接金流"

    def payment_hint
      ready_providers.any? ? "現在是測試模式，客人還不能真的付款" : "綠界有公開的測試帳號，不用申請就能先試"
    end

    def shipping_ready?
      return false unless ShippingMethod.active.exists?

      Product.on_sale.where(shipping_class: "art").none? || ShippingMethod.active.where(handles_art: true).exists?
    end

    def mail_ready? = !Rails.env.production? || Rails.configuration.action_mailer.perform_deliveries != false
end
