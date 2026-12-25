# 與 Google、Meta 的數據串接設定。憑證加密存放，畫面上不會再顯示
class Integration < ApplicationRecord
  CODES = %w[google meta].freeze

  serialize :credentials, coder: JSON, type: Hash
  encrypts :credentials

  validates :code, uniqueness: true, inclusion: { in: CODES }

  def self.for(code) = find_or_create_by!(code:)

  def to_param = code
  def label = { "google" => "Google（GA4、Search Console）", "meta" => "Meta 廣告" }.fetch(code)
end
