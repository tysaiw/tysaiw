# 後台使用者。前台顧客不需要帳號，所以沒有顧客密碼可以外洩。
class User < ApplicationRecord
  ROLES = {
    "owner" => "擁有者",
    "manager" => "店務",
    "editor" => "編輯"
  }.freeze

  # 編輯看不到顧客個資；金鑰、使用者、商店設定只有擁有者能碰
  PERMISSIONS = {
    "owner" => %i[catalog inventory orders refunds design content analytics settings payments users audit],
    "manager" => %i[catalog inventory orders refunds design content analytics],
    "editor" => %i[catalog design content]
  }.freeze
  PERMISSION_LABELS = {
    catalog: "商品與系列", inventory: "庫存", orders: "訂單與詢價", refunds: "退款", design: "版型", content: "頁面、選單、圖片",
    analytics: "數據", settings: "商店設定與配送", payments: "金流金鑰", users: "使用者", audit: "操作紀錄"
  }.freeze

  OTP_ATTEMPTS_BEFORE_LOCK = 6
  OTP_LOCK = 15.minutes
  RECOVERY_CODE_COUNT = 10
  WEAK_PASSWORDS = %w[123456789012 passwordpassword password1234 qwertyuiop12 adminadminadmin iloveyou1234 000000000000 111111111111].freeze

  has_secure_password

  has_many :admin_sessions, dependent: :destroy
  has_many :audit_logs, dependent: :nullify

  encrypts :otp_secret
  serialize :recovery_code_digests, coder: JSON, type: Array
  encrypts :recovery_code_digests

  normalizes :email_address, with: ->(value) { value.strip.downcase }
  normalizes :name, with: ->(value) { value.strip }

  validates :name, presence: true, length: { maximum: 60 }
  validates :email_address, presence: true, length: { maximum: 254 },
    format: { with: URI::MailTo::EMAIL_REGEXP }, uniqueness: { case_sensitive: false }
  validates :role, inclusion: { in: ROLES.keys }
  validates :password, length: { minimum: 12 }, allow_nil: true
  validate :password_not_guessable
  validate :keep_one_owner, on: :update

  before_destroy :ensure_another_owner

  scope :active, -> { where(active: true) }

  def owner? = role == "owner"
  def role_label = ROLES.fetch(role)
  def can?(permission) = PERMISSIONS.fetch(role).include?(permission)

  def two_factor? = otp_enabled_at.present?
  def otp_locked? = locked_until.present? && locked_until.future?

  def otp_provisioning_uri(secret = otp_secret)
    ROTP::TOTP.new(secret, issuer: StoreSetting.current.name).provisioning_uri(email_address)
  end

  # 同一組驗證碼只能用一次，即使兩個請求同時送到
  def verify_otp(code)
    return false if otp_secret.blank? || otp_locked?

    matched_at = ROTP::TOTP.new(otp_secret).verify(code.to_s.gsub(/\s/, ""), drift_behind: 30, drift_ahead: 30, after: otp_last_step)
    accepted = matched_at.present? && claim_otp_step(matched_at)
    accepted ? clear_otp_failures : record_otp_failure
    accepted
  end

  def enable_two_factor!(secret, code)
    matched_at = ROTP::TOTP.new(secret).verify(code.to_s.gsub(/\s/, ""), drift_behind: 30, drift_ahead: 30)
    return unless matched_at

    codes = Array.new(RECOVERY_CODE_COUNT) { generate_recovery_code }
    update!(otp_secret: secret, otp_enabled_at: Time.current, otp_last_step: matched_at,
      recovery_code_digests: codes.map { |plain| digest_recovery_code(plain) })
    codes
  end

  def disable_two_factor!
    update!(otp_secret: nil, otp_enabled_at: nil, otp_last_step: nil, recovery_code_digests: [])
  end

  def regenerate_recovery_codes!
    codes = Array.new(RECOVERY_CODE_COUNT) { generate_recovery_code }
    update!(recovery_code_digests: codes.map { |plain| digest_recovery_code(plain) })
    codes
  end

  def redeem_recovery_code(code)
    return false if otp_locked?

    digest = digest_recovery_code(code)
    redeemed = with_lock do
      next false unless recovery_code_digests.include?(digest)
      update!(recovery_code_digests: recovery_code_digests - [ digest ])
    end
    redeemed ? clear_otp_failures : record_otp_failure
    redeemed
  end

  private
    def claim_otp_step(timestamp)
      claimed = self.class.where(id: id).where("otp_last_step IS NULL OR otp_last_step < ?", timestamp).update_all(otp_last_step: timestamp)
      self.otp_last_step = timestamp
      clear_attribute_change(:otp_last_step)
      claimed == 1
    end

    def record_otp_failure
      with_lock do
        failures = failed_sign_ins + 1
        locked = failures >= OTP_ATTEMPTS_BEFORE_LOCK
        update_columns(failed_sign_ins: locked ? 0 : failures, locked_until: locked ? OTP_LOCK.from_now : locked_until)
      end
    end

    def clear_otp_failures
      update_columns(failed_sign_ins: 0, locked_until: nil)
    end

    def generate_recovery_code
      SecureRandom.alphanumeric(10, chars: [ *"a".."h", *"j".."n", *"p".."z", *"2".."9" ]).insert(5, "-")
    end

    def digest_recovery_code(code)
      OpenSSL::Digest::SHA256.hexdigest("recovery:#{id}:#{code.to_s.downcase.gsub(/[^a-z0-9]/, "")}")
    end

    def password_not_guessable
      return if password.blank?

      lowered = password.downcase
      local_part = email_address.to_s.split("@").first.to_s
      if WEAK_PASSWORDS.include?(lowered) || lowered.chars.uniq.size < 5 || (local_part.length >= 4 && lowered.include?(local_part))
        errors.add(:password, "太容易猜到，請避免重複字元、常見密碼或包含自己的 Email")
      end
    end

    def keep_one_owner
      return unless (role_changed? && role_was == "owner") || (active_changed? && !active?)
      return unless role_was == "owner"

      errors.add(:base, "至少要保留一位啟用中的擁有者") unless other_active_owners?
    end

    def ensure_another_owner
      return if role_in_database != "owner" || other_active_owners?

      errors.add(:base, "至少要保留一位啟用中的擁有者")
      throw :abort
    end

    def other_active_owners?
      User.active.where(role: "owner").where.not(id: id).exists?
    end
end
