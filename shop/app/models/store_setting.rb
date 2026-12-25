class StoreSetting < ApplicationRecord
  belongs_to :social_image, class_name: "MediaAsset", optional: true

  normalizes :ga4_measurement_id, :meta_pixel_id, :google_site_verification, :contact_email, :contact_phone,
    with: ->(value) { value.strip }

  validates :name, presence: true, length: { maximum: 60 }
  validates :tagline, :company_name, length: { maximum: 120 }
  validates :seo_description, :contact_address, :closed_message, length: { maximum: 300 }
  validates :contact_email, format: { with: URI::MailTo::EMAIL_REGEXP }, allow_blank: true
  validates :company_tax_id, tax_id: true, allow_blank: true
  # 追蹤碼會寫進頁面，只接受平台規定的格式，不讓人貼程式碼
  validates :ga4_measurement_id, format: { with: /\AG-[A-Z0-9]{4,16}\z/, message: "格式應為 G-XXXXXXXXXX" }, allow_blank: true
  validates :meta_pixel_id, format: { with: /\A\d{8,20}\z/, message: "應為純數字" }, allow_blank: true
  validates :google_site_verification, format: { with: /\A[A-Za-z0-9_-]{20,100}\z/, message: "只需要 content 裡的那串代碼" }, allow_blank: true
  validates :instant_hold_minutes, numericality: { only_integer: true, in: 10..180 }
  validates :offline_hold_days, :original_offline_hold_days, numericality: { only_integer: true, in: 1..7 }

  def self.current
    first || create_or_find_by!(id: 1)
  end
end
