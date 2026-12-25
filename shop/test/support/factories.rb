# 測試資料。只建立測試真正需要的欄位
module Factories
  ECPAY = Gateways::Ecpay.public_test_credentials
  NEWEBPAY = { "merchant_id" => "MS350000001", "hash_key" => "12345678901234567890123456789012", "hash_iv" => "1234567890123456" }.freeze
  LINE_PAY = { "channel_id" => "1234567890", "channel_secret" => "a917ab6a2367b536f8e5a6e2977e06f4" }.freeze
  BANK = { "bank_code" => "822", "bank_name" => "中國信託 測試分行", "account_number" => "123456789012", "account_name" => "測試商店" }.freeze

  def create_product(title: "帆布提袋", stock: 5, price: 680, **attributes)
    product = Product.new({ title:, kind: "standard", status: "active", option_names: [] }.merge(attributes))
    product.variants.build(price:, sku: "SKU-#{SecureRandom.hex(4)}")
    product.save!
    stock_up(product.variants.first, stock)
    product.reload
  end

  def create_original(title: "午後的港口", price: 68_000, **attributes)
    product = Product.new({ title:, kind: "original", status: "active", artist_name: "測試畫家", medium: "油彩、畫布", height_cm: 72.5, width_cm: 91 }.merge(attributes))
    product.variants.build(price:)
    product.save!
    stock_up(product.variants.first, 1)
    product.reload
  end

  def create_shirt(stock: 4)
    product = Product.new(title: "工作襯衫", kind: "standard", status: "active", option_names: %w[尺寸 顏色])
    [ %w[S 藍], %w[S 白], %w[M 藍] ].each_with_index { |(size, color), index| product.variants.build(option1: size, option2: color, price: 1200 + index * 100, position: index) }
    product.save!
    product.variants.each { |variant| stock_up(variant, stock) }
    product.reload
  end

  def stock_up(variant, quantity)
    Inventory::Ledger.receive!(variant, quantity) if quantity.positive?
  end

  def shipping_method(handles_art: false, **attributes)
    ShippingMethod.create!({ name: handles_art ? "藝術品專車" : "宅配", fee: handles_art ? 1500 : 100, handles_art: }.merge(attributes))
  end

  def enable_provider(code, credentials: nil, test_mode: true, methods: nil)
    PaymentProvider.ensure_all!
    provider = PaymentProvider.find_by!(code:)
    test_mode = false if code == "bank_transfer"
    credentials ||= { "ecpay" => ECPAY, "newebpay" => NEWEBPAY, "line_pay" => LINE_PAY, "bank_transfer" => BANK }.fetch(code)
    provider.assign_credentials(credentials, test_mode:)
    provider.update!(enabled: true, test_mode:, enabled_methods: methods || provider.gateway_class.payment_methods.keys)
    provider
  end

  def cart_with(*lines)
    cart = Cart.create!
    lines.each { |variant, quantity| cart.add(variant, quantity || 1) }
    cart
  end

  def checkout_attributes(source, method: nil, payment_choice: "ecpay:credit", **overrides)
    fee = source.fixed_shipping_fee || method.fee_for(source.subtotal)
    { customer_name: "王小明", email: "buyer@example.com", phone: "0912-345-678", shipping_method_id: method&.id, city: "臺北市", district: "中正區",
      address_line: "重慶南路一段 122 號", invoice_type: "personal", payment_choice:, expected_total: source.subtotal + fee, agreed: "1" }.merge(overrides)
  end

  def place_order(variant, quantity: 1, method: nil, payment_choice: "ecpay:credit", **overrides)
    enable_provider(payment_choice.split(":").first) unless PaymentProvider.where(code: payment_choice.split(":").first, enabled: true).exists?
    method ||= ShippingMethod.active.find_by(handles_art: variant.product.shipping_class == "art") || shipping_method(handles_art: variant.product.shipping_class == "art")
    cart = cart_with([ variant, quantity ])
    form = CheckoutForm.new(checkout_attributes(cart, method:, payment_choice:, **overrides))
    form.source = cart
    raise "表單不正確：#{form.errors.full_messages}" unless form.valid?

    Orders::Place.call(source: cart, form:)
  end

  def start_payment(order, choice: "ecpay:credit")
    picked = PaymentProvider.find_choice(choice, amount: order.total, staff: true)
    Payments::Start.call(order:, choice: picked, base_url: "https://shop.example.com")
  end

  def trade_for(payment)
    PaymentSimulator.open(provider: payment.provider, number: payment.merchant_trade_no, amount: payment.amount, method: payment.payment_method, urls: {})
  end

  def create_user(role: "owner", two_factor: false, **attributes)
    user = User.create!({ name: "測試管理者", email_address: "#{role}-#{SecureRandom.hex(3)}@example.com", password: "correct horse battery", role: }.merge(attributes))
    user.enable_two_factor!(secret = ROTP::Base32.random, ROTP::TOTP.new(secret).now) if two_factor
    user
  end
end
