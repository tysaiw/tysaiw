# 後台登入工作階段。cookie 裡是隨機權杖，資料庫只存雜湊，資料庫外洩也無法拿來登入。
class AdminSession < ApplicationRecord
  IDLE_TIMEOUT = 12.hours
  ABSOLUTE_TIMEOUT = 7.days
  ELEVATION = 15.minutes

  belongs_to :user

  scope :stale, -> { where(expires_at: ..Time.current).or(where(last_seen_at: ..IDLE_TIMEOUT.ago)) }

  class << self
    def start!(user:, ip_address:, user_agent:)
      token = SecureRandom.urlsafe_base64(32)
      now = Time.current
      record = create!(user:, token_digest: digest(token), ip_address:, user_agent: user_agent.to_s.first(255),
        last_seen_at: now, expires_at: now + ABSOLUTE_TIMEOUT, elevated_at: now)
      [ record, token ]
    end

    def find_active(token)
      return if token.blank?

      record = includes(:user).find_by(token_digest: digest(token))
      record if record&.usable?
    end

    def digest(token) = OpenSSL::Digest::SHA256.hexdigest(token.to_s)
  end

  def usable?
    user.active? && expires_at.future? && last_seen_at > IDLE_TIMEOUT.ago
  end

  def seen!
    update_columns(last_seen_at: Time.current) if last_seen_at < 5.minutes.ago
  end

  # 看金鑰、改權限、退款這類操作，要求 15 分鐘內重新驗證過
  def elevated? = elevated_at.present? && elevated_at > ELEVATION.ago
  def elevate! = update!(elevated_at: Time.current)
end
