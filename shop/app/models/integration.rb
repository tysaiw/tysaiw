# 與 Google、Meta 的數據串接設定。憑證加密存放，畫面上不會再顯示。
#
# credentials：google 是 client_id、client_secret、refresh_token、measurement_secret；meta 是 access_token
# config：選了哪個資源、可選的清單、上次回傳購買的結果。這裡不放任何秘密
class Integration < ApplicationRecord
  CODES = %w[google meta].freeze
  LABELS = { "google" => "Google", "meta" => "Meta" }.freeze
  FORMATS = {
    "client_id" => [ /\A[\w\-.]+\.apps\.googleusercontent\.com\z/, "用戶端 ID 的結尾應該是 .apps.googleusercontent.com" ],
    "client_secret" => [ /\A[!-~]{10,200}\z/, "用戶端密鑰的格式不對，請重新複製" ],
    "measurement_secret" => [ /\A[\w\-]{10,80}\z/, "Measurement Protocol API 密鑰的格式不對，請重新複製" ],
    "access_token" => [ /\A[!-~]{30,1000}\z/, "權杖的格式不對，請重新複製，中間不能有空白或換行" ]
  }.freeze
  TARGETS = {
    "ga4_property" => [ /\Aproperties\/\d{1,20}\z/, "GA4 資源編號應為純數字" ],
    "search_site" => [ %r{\A(sc-domain:[a-z0-9.\-]{3,200}|https?://[a-z0-9.\-]{3,200}(:\d+)?/[\w\-./]*)\z}i, "Search Console 資源應為網址，或 sc-domain: 加上網域" ],
    "ad_account" => [ /\Aact_\d{3,20}\z/, "廣告帳號編號應為純數字" ]
  }.freeze
  # 換了資源之後，舊資源的數據就不能再混在一起看
  SOURCES = { "ga4_property" => "ga4", "search_site" => "gsc", "ad_account" => "meta" }.freeze

  serialize :credentials, coder: JSON, type: Hash
  encrypts :credentials

  validates :code, uniqueness: true, inclusion: { in: CODES }
  validate :values_well_formed

  before_save { self.enabled = ready? }
  after_save :forget_previous_metrics

  scope :active, -> { where(enabled: true) }

  def self.for(code) = find_or_create_by!(code:)

  def to_param = code
  def label = LABELS.fetch(code)
  def google? = code == "google"

  def connected? = credentials[google? ? "refresh_token" : "access_token"].present?
  def ready? = connected? && targets.any?
  def targets = config.slice(*(google? ? %w[ga4_property search_site] : %w[ad_account])).compact_blank

  def state
    return :off unless connected?
    return :choosing unless ready?

    last_error.present? ? :failing : :working
  end

  def options(name) = Array(config.dig("options", name))
  def option_label(name, value) = options(name).to_h { |id, title| [ id, title ] }[value] || value

  # Google 的 OAuth 同意畫面停在「測試中」時，授權七天後就會失效
  def expires_at = config["expires_at"].presence && Time.zone.parse(config["expires_at"])

  # 背景工作和後台可能同時改 config，所以只更新給定的欄位
  def remember(values)
    with_lock { update!(config: config.merge(values)) }
  end

  def disconnect!
    Analytics::Google::Authorization.new(self).revoke if google? && connected?
    update!(credentials: {}, config: {}, last_error: nil)
  end

  private
    def values_well_formed
      FORMATS.each { |key, (format, message)| errors.add(:base, message) if credentials[key].present? && !credentials[key].match?(format) }
      TARGETS.each { |key, (format, message)| errors.add(:base, message) if config[key].present? && !config[key].match?(format) }
    end

    def forget_previous_metrics
      before, after = saved_change_to_config
      return unless after

      SOURCES.each do |key, source|
        next if after[key].blank? || before.to_h[key] == after[key]

        MetricDay.where(source:).delete_all
        MetricSnapshot.where(source:).delete_all
      end
    end
end
