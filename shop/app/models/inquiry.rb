class Inquiry < ApplicationRecord
  STATUSES = { "open" => "待回覆", "quoted" => "已報價", "won" => "已成交", "closed" => "已結案" }.freeze

  belongs_to :product, optional: true
  has_many :quotes, -> { order(created_at: :desc) }, dependent: :nullify

  encrypts :name, :phone, :message, :internal_note
  encrypts :email, deterministic: true, downcase: true

  normalizes :email, with: ->(value) { value.strip.downcase }
  normalizes :name, :phone, with: ->(value) { value.strip }

  validates :name, presence: true, length: { maximum: 60 }
  validates :email, presence: true, length: { maximum: 254 }, format: { with: URI::MailTo::EMAIL_REGEXP }
  validates :phone, length: { maximum: 30 }
  validates :message, length: { maximum: 2000 }
  validates :product_title, presence: true
  validates :status, inclusion: { in: STATUSES.keys }

  scope :recent, -> { order(created_at: :desc) }
  scope :open, -> { where(status: "open") }

  def status_label = STATUSES.fetch(status)
end
