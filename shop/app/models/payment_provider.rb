# 一家金流的設定。測試與正式的金鑰分開存放，切換模式不用重填，
# 切到正式之後，先前的測試付款也還查得到、退得掉。
class PaymentProvider < ApplicationRecord
  serialize :credentials, coder: JSON, type: Hash
  encrypts :credentials

  validates :code, uniqueness: true, inclusion: { in: ->(_) { Gateways.codes } }
  validate :credentials_present_when_enabled
  validate :credentials_well_formed, if: :credentials_changed?

  before_validation :normalize_choices

  scope :ordered, -> { order(:position, :id) }

  Choice = Data.define(:provider, :payment_method) do
    def key = "#{provider.code}:#{payment_method}"
    def gateway = provider.gateway_class
    def label = gateway.method_label(payment_method)
    def provider_label = gateway.label
    def offline? = gateway.offline?(payment_method)
    def slow? = gateway.slow?(payment_method)
    def test? = provider.test_mode?
  end

  class << self
    def ensure_all!
      Gateways.codes.each_with_index { |code, index| create_with(position: index).find_or_create_by!(code:) }
    end

    # 結帳頁可選的付款方式。測試模式的金流在正式環境只給登入中的管理者看，
    # 否則任何人都能用公開的測試卡號「付款」拿到商品。
    # 條碼繳費要好幾天才知道付了沒，只有一件的原作等不起：放著會擋住別人，不放又可能賣兩次。
    def choices(amount:, staff: false, one_of_a_kind: false)
      ordered.where(enabled: true).select { |provider| provider.open_to?(staff:) }.flat_map do |provider|
        provider.gateway_class.payment_methods.filter_map do |key, spec|
          next if one_of_a_kind && spec.slow

          Choice.new(provider:, payment_method: key) if provider.enabled_methods.include?(key) && spec.accepts?(amount)
        end
      end
    end

    def find_choice(key, **)
      choices(**).find { |choice| choice.key == key }
    end
  end

  # 目前的狀態：off 沒啟用、testing 測試中、live 正式收款
  def state
    return :off unless enabled? && configured?

    test_mode? ? :testing : :live
  end

  # 匯款沒有金流公司，不分測試與正式
  def modes = code == "bank_transfer" ? [ false ] : [ true, false ]

  # 上一次測試連線的結果
  def check_result(test_mode:) = checks[test_mode ? "test" : "live"]

  def record_check!(test_mode:, ok:, message:)
    update!(checks: checks.merge((test_mode ? "test" : "live") => { "ok" => ok, "message" => message.to_s.first(300), "at" => Time.current.iso8601 }))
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

  # 不算機密的欄位（特店編號、匯款帳戶）直接顯示，方便核對
  def visible_credential(field, test_mode:) = field.secret ? nil : credentials_for(test_mode)[field.key]

  private
    def normalize_choices
      self.enabled_methods = enabled_methods & gateway_class.payment_methods.keys
      # 只有一種付款方式的金流不用另外勾選
      self.enabled_methods = gateway_class.payment_methods.keys if gateway_class.payment_methods.one?
      self.test_mode = false if modes == [ false ]
    end

    # 少複製一碼、多一個空白是最常見的串接錯誤，存檔時就先擋下來
    def credentials_well_formed
      modes.each do |test_mode|
        gateway_class.credential_fields.each do |field|
          value = credentials_for(test_mode)[field.key].to_s
          next if value.empty? || field.pattern.nil? || value.match?(/\A(?:#{field.pattern})\z/)

          prefix = modes.size > 1 ? "#{test_mode ? "測試" : "正式"}金鑰的" : ""
          errors.add(:base, "#{prefix}#{field.label} 格式不對，應該是#{field.hint}，你填的是 #{value.length} 碼")
        end
      end
    end

    def credentials_present_when_enabled
      errors.add(:base, "啟用前請先填完金鑰") if enabled? && !configured?
      errors.add(:base, "至少要勾選一種付款方式") if enabled? && enabled_methods.empty?
    end
end
