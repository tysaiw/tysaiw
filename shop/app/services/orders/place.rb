module Orders
  # 送出訂單：鎖住購物車、重新計價、建立訂單並保留庫存，全部成功或全部取消。
  # source 是購物車或報價單。
  class Place
    def self.call(...) = new(...).call

    def initialize(source:, form:, attribution: {}, client_ip: nil, user_agent: nil)
      @source = source
      @form = form
      @attribution = attribution
      @client_ip = client_ip
      @user_agent = user_agent
    end

    def call
      ApplicationRecord.transaction do
        # 連按兩次送出時，第二個請求會等在這裡，醒來後購物車已經清空
        @source.lock!
        lines = @source.order_lines
        raise NothingToBuy if lines.empty?

        subtotal = lines.sum(&:total)
        shipping_fee = @source.fixed_shipping_fee || @form.shipping_method.fee_for(subtotal)
        total = subtotal + shipping_fee
        # 顧客看到的金額只拿來比對，實收一律以伺服器重算的為準
        raise TotalChanged if @form.expected_total.to_i != total

        order = Order.create!(customer_attributes.merge(
          subtotal:, shipping_fee:, total:, quote: @source.quote, attribution: @attribution, client_ip: @client_ip,
          user_agent: @user_agent.to_s.first(255), reserved_until: StoreSetting.current.instant_hold_minutes.minutes.from_now
        ))
        lines.each { |line| add_item(order, line) }
        Inventory::Ledger.reserve!(order)
        order.log!("placed", "顧客送出訂單", user: nil)
        @source.placed!(order)
        order
      end
    end

    private
      def add_item(order, line)
        variant = line.variant
        product = variant.product
        order.order_items.create!(
          product:, variant:, media_asset: variant.image, kind: product.kind, title: product.title, variant_title: variant.title,
          sku: variant.sku, unit_price: line.unit_price, quantity: line.quantity
        )
      end

      def customer_attributes
        shipping = @form.shipping_method
        needs_address = @form.address_required?
        {
          email: @form.email, phone: @form.phone, customer_name: @form.customer_name, customer_note: @form.customer_note.presence,
          city: (@form.city if needs_address), district: (@form.district if needs_address),
          postal_code: (TaiwanAddress.postal_code(@form.city, @form.district) if needs_address),
          address_line: (@form.address_line if needs_address),
          shipping_method: shipping, shipping_method_name: shipping&.name || "作品專人配送",
          invoice_type: @form.invoice_type,
          invoice_carrier: (@form.invoice_carrier.presence if @form.invoice_type == "personal"),
          invoice_tax_id: (@form.invoice_tax_id if @form.invoice_type == "company"),
          invoice_title: (@form.invoice_title if @form.invoice_type == "company"),
          invoice_love_code: (@form.invoice_love_code if @form.invoice_type == "donate")
        }
      end
  end
end
