# 結帳表單。只收需要的欄位，並把電話、統編、載具整理成固定格式。
class CheckoutForm
  include ActiveModel::Model
  include ActiveModel::Attributes

  CARRIER_PATTERNS = {
    phone_barcode: /\A\/[0-9A-Z.+\-]{7}\z/,
    citizen_certificate: /\A[A-Z]{2}\d{14}\z/
  }.freeze

  attribute :customer_name, :string
  attribute :email, :string
  attribute :phone, :string
  attribute :shipping_method_id, :integer
  attribute :city, :string
  attribute :district, :string
  attribute :address_line, :string
  attribute :customer_note, :string
  attribute :invoice_type, :string, default: "personal"
  attribute :invoice_carrier, :string
  attribute :invoice_tax_id, :string
  attribute :invoice_title, :string
  attribute :invoice_love_code, :string
  attribute :payment_choice, :string
  attribute :expected_total, :integer
  attribute :agreed, :boolean, default: false

  attr_accessor :source, :staff

  validates :customer_name, presence: true, length: { maximum: 40 }
  validates :email, presence: true, length: { maximum: 254 }, format: { with: URI::MailTo::EMAIL_REGEXP, allow_blank: true }
  validates :phone, presence: true, format: { with: /\A0\d{8,9}\z/, message: "格式不對，請填 09 開頭的手機，或含區碼的市話", allow_blank: true }
  validates :customer_note, length: { maximum: 500 }
  validates :invoice_type, inclusion: { in: Order::INVOICE_TYPES.keys }
  validates :agreed, acceptance: { accept: true, message: "請先同意購物條款" }
  validate :shipping_available
  validate :address_complete, if: :address_required?
  validate :invoice_details
  validate :payment_available

  def initialize(attributes = {})
    super
    self.customer_name = customer_name.to_s.squish
    self.email = email.to_s.strip.downcase
    self.phone = normalize_phone(phone)
    self.address_line = address_line.to_s.squish
    self.customer_note = customer_note.to_s.strip
    self.invoice_carrier = invoice_carrier.to_s.strip.upcase
    self.invoice_tax_id = invoice_tax_id.to_s.gsub(/\D/, "")
    self.invoice_title = invoice_title.to_s.squish
    self.invoice_love_code = invoice_love_code.to_s.gsub(/\D/, "")
  end

  def shipping_methods = @shipping_methods ||= source.shipping_options.to_a
  def shipping_method = shipping_methods.find { |method| method.id == shipping_method_id }
  def fixed_shipping? = !source.fixed_shipping_fee.nil?
  def address_required? = fixed_shipping? || shipping_method.nil? || shipping_method.requires_address?

  def shipping_fee = source.fixed_shipping_fee || shipping_method&.fee_for(source.subtotal) || 0
  def total = source.subtotal + shipping_fee

  def payment_choices = @payment_choices ||= PaymentProvider.choices(amount: total, staff:, one_of_a_kind: source.lines.any? { |line| line.variant.product.original_work? })
  def choice = payment_choices.find { |candidate| candidate.key == payment_choice }

  private
    def normalize_phone(value)
      digits = value.to_s.gsub(/[^\d+]/, "").sub(/\A\+?886/, "0").gsub(/\D/, "")
      digits.sub(/\A00/, "0")
    end

    def shipping_available
      return if fixed_shipping? || shipping_method

      errors.add(:shipping_method_id, shipping_methods.empty? ? "目前沒有可用的配送方式，請聯絡店家" : "請選擇配送方式")
    end

    def address_complete
      errors.add(:district, "請選擇縣市與鄉鎮市區") unless TaiwanAddress.valid?(city, district)
      errors.add(:address_line, "請填寫街道地址") if address_line.length < 4
      errors.add(:address_line, "地址太長了") if address_line.length > 120
    end

    def invoice_details
      case invoice_type
      when "personal"
        return if invoice_carrier.blank? || CARRIER_PATTERNS.values.any? { |pattern| invoice_carrier.match?(pattern) }
        errors.add(:invoice_carrier, "手機條碼是 / 開頭共 8 碼，自然人憑證是 2 個英文字母加 14 碼數字")
      when "company"
        errors.add(:invoice_tax_id, "不是有效的統一編號") unless TaxIdValidator.valid?(invoice_tax_id)
        errors.add(:invoice_title, "請填公司抬頭") if invoice_title.blank? || invoice_title.length > 60
      when "donate"
        errors.add(:invoice_love_code, "愛心碼是 3 到 7 碼數字") unless invoice_love_code.match?(/\A\d{3,7}\z/)
      end
    end

    def payment_available
      errors.add(:payment_choice, "請選擇付款方式") unless choice
    end
end
