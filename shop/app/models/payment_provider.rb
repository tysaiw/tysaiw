# 一家金流的設定。測試與正式的金鑰分開存放，切換模式不用重填，
# 切到正式之後，先前的測試付款也還查得到、退得掉。
class PaymentProvider < ApplicationRecord
  serialize :credentials, coder: JSON, type: Hash
  encrypts :credentials

  validates :code, uniqueness: true, inclusion: { in: ->(_) { Gateways.codes } }
  validate :credentials_present_when_enabled

  before_save { self.enabled_methods = enabled_methods & gateway_class.payment_methods.keys }

  scope :ordered, -> { order(:position, :id) }

  Choice = Data.define(:provider, :payment_method) do
    def key = "#{provider.code}:#{payment_method}"
    def gateway = provider.gateway_class
    def label = gateway.method_label(payment_method)
    def provider_label = gateway.label
    def offline? = gateway.offline?(payment_method)
    def test? = provider.test_mode?
  end

  class << self
    def ensure_all!
      Gateways.codes.each_with_index { |code, index| create_with(position: index).find_or_create_by!(code:) }
    end

    # 結帳頁可選的付款方式。測試模式的金流在正式環境只給登入中的管理者看，
    # 否則任何人都能用公開的測試卡號「付款」拿到商品。
    def choices(amount:, staff: false)
      ordered.where(enabled: true).select { |provider| provider.open_to?(staff:) }.flat_map do |provider|
        provider.gateway_class.payment_methods.filter_map do |key, spec|
          Choice.new(provider:, payment_method: key) if provider.enabled_methods.include?(key) && spec.accepts?(amount)
        end
      end
    end

    def find_choice(key, amount:, staff: false)
      choices(amount:, staff:).find { |choice| choice.key == key }
    end
  end

  def gateway_class = Gateways.for(code)
  def gateway(test_mode: self.test_mode) = gateway_class.new(credentials: credentials_for(test_mode), test_mode:)
  def label = gateway_class.label
  def to_param = code
  def credentials_for(test_mode) = credentials.fetch(test_mode ? "test" : "live", {})
  def configured?(test_mode: self.test_mode) = gateway_class.credential_fields.reject(&:optional).all? { |field| credentials_for(test_mode)[field.key].present? }
  def open_to?(staff:) = configured? && (!test_mode? || staff || !Rails.env.production?)

  # 留空代表不變更，畫面上永遠不會把已存的金鑰吐回去
  def assign_credentials(input, test_mode:)
    merged = credentials_for(test_mode).dup
    gateway_class.credential_fields.each do |field|
      value = input[field.key].to_s.strip
      merged[field.key] = value if value.present?
    end
    self.credentials = credentials.merge((test_mode ? "test" : "live") => merged)
  end

  def masked_credential(key, test_mode:)
    value = credentials_for(test_mode)[key].to_s
    return if value.blank?

    value.length > 8 ? "••••••#{value.last(3)}" : "••••••"
  end

  private
    def credentials_present_when_enabled
      errors.add(:base, "啟用前請先填完金鑰") if enabled? && !configured?
      errors.add(:base, "至少要勾選一種付款方式") if enabled? && enabled_methods.empty?
    end
end
