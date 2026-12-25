class Order < ApplicationRecord
  NUMBER_ALPHABET = [ *"A".."H", "J", "K", *"M".."N", *"P".."Z", *"2".."9" ].freeze
  INVOICE_TYPES = { "personal" => "個人發票", "company" => "公司統編", "donate" => "捐贈發票" }.freeze
  CANCEL_REASONS = { "expired" => "逾期未付款", "customer" => "顧客取消", "store" => "店家取消" }.freeze
  STATES = {
    awaiting_payment: "待付款", to_ship: "待出貨", shipped: "已出貨", completed: "已完成",
    refunded: "已退款", cancelled: "已取消"
  }.freeze
  MAX_PAYMENT_ATTEMPTS = 12

  has_secure_token :access_token, length: 40

  encrypts :email, deterministic: true, downcase: true
  encrypts :phone, deterministic: true
  encrypts :customer_name, :address_line, :customer_note, :internal_note, :invoice_carrier

  belongs_to :shipping_method, optional: true
  belongs_to :quote, optional: true
  has_many :order_items, -> { order(:id) }, dependent: :destroy, inverse_of: :order
  has_many :order_events, -> { order(:created_at, :id) }, dependent: :delete_all
  has_many :payments, -> { order(:id) }, dependent: :restrict_with_error, inverse_of: :order
  has_many :refunds, -> { order(:id) }, dependent: :restrict_with_error
  has_many :inventory_movements, dependent: :nullify

  before_validation(on: :create) { self.number ||= self.class.generate_number }

  validates :number, :email, :phone, :customer_name, :shipping_method_name, presence: true
  validates :invoice_type, inclusion: { in: INVOICE_TYPES.keys }

  scope :recent, -> { order(created_at: :desc, id: :desc) }
  scope :real, -> { where(test: false) }
  scope :paid, -> { where(payment_status: %w[paid partially_refunded refunded]) }
  scope :awaiting_payment, -> { where(payment_status: "pending", cancelled_at: nil) }
  scope :to_ship, -> { where(payment_status: %w[paid partially_refunded], fulfillment_status: "unfulfilled", cancelled_at: nil) }
  scope :shipped, -> { where(fulfillment_status: %w[shipped delivered], cancelled_at: nil) }
  scope :cancelled, -> { where.not(cancelled_at: nil) }
  scope :needs_attention, -> { where.not(attention_reason: nil) }
  scope :overdue, -> { awaiting_payment.where(reserved_until: ..Time.current) }

  def self.generate_number
    loop do
      candidate = "#{Time.zone.today.strftime("%y%m%d")}-#{Array.new(5) { NUMBER_ALPHABET.sample(random: SecureRandom) }.join}"
      return candidate unless exists?(number: candidate)
    end
  end

  # 個資是加密存放，所以搜尋只支援訂單編號開頭，或完整的 Email、電話
  def self.search(term)
    term = term.to_s.strip
    return all if term.empty?
    return where(email: term.downcase) if term.include?("@")

    digits = term.gsub(/\D/, "")
    return where(phone: digits) if digits.length.between?(9, 10) && term.match?(/\A[\d\s\-+()]+\z/)

    where("orders.number ILIKE ?", "#{sanitize_sql_like(term)}%")
  end

  def to_param = number

  def paid? = payment_status != "pending"
  def cancelled? = cancelled_at.present?
  def payable? = !paid? && !cancelled? && reserved_until&.future? && payments.size < MAX_PAYMENT_ATTEMPTS

  def state
    return :cancelled if cancelled?
    return :refunded if payment_status == "refunded"
    return :awaiting_payment unless paid?

    { "unfulfilled" => :to_ship, "shipped" => :shipped, "delivered" => :completed }.fetch(fulfillment_status)
  end

  def state_label = STATES.fetch(state)
  def invoice_type_label = INVOICE_TYPES.fetch(invoice_type)
  def full_address = [ postal_code, city, district, address_line ].compact_blank.join(" ").presence
  def net_total = total - refunded_total
  def item_count = order_items.sum(&:quantity)
  def one_of_a_kind? = order_items.any? { |item| item.kind == "original" }

  def settled_payment = payments.select(&:paid?).last
  def open_payment = payments.reject { |payment| payment.status.in?(%w[failed expired]) }.last

  # 已退金額＝各筆付款退回的總和，扣掉重複付款多收的部分
  def sync_refund_status!
    settled = payments.reload.select(&:paid?)
    overpaid = settled.sum(&:amount) - total
    returned = [ settled.sum(&:refunded_amount) - [ overpaid, 0 ].max, 0 ].max
    status = returned >= total ? "refunded" : (returned.positive? ? "partially_refunded" : "paid")
    update!(refunded_total: returned, payment_status: status)
  end

  def log!(kind, message, user: Current.user)
    order_events.create!(kind:, message: message.to_s.first(250), user:, created_at: Time.current)
  end

  def flag!(reason)
    combined = [ attention_reason, reason ].compact_blank.uniq.join("；").first(250)
    update!(attention_reason: combined)
    log!("attention", reason)
  end
end
