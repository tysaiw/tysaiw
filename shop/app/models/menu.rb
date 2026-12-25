# 導覽選單。最多兩層，網址經過 SafeUrl 檢查
class Menu < ApplicationRecord
  MAX_ITEMS = 30
  HANDLES = { "main" => "主選單", "footer" => "頁尾選單", "policies" => "政策選單" }.freeze

  Item = Data.define(:label, :url, :children)

  before_validation { self.items = self.class.clean(items) }
  validates :handle, presence: true, uniqueness: true, format: { with: /\A[a-z0-9-]{1,40}\z/ }
  validates :title, presence: true, length: { maximum: 40 }

  class << self
    def clean(rows, depth: 0)
      Array.wrap(rows).grep(Hash).first(MAX_ITEMS).filter_map do |row|
        label = row["label"].to_s.squish.first(40)
        url = SafeUrl.clean(row["url"].to_s.first(500))
        next if label.empty? || url.empty?

        { "label" => label, "url" => url, "children" => depth.zero? ? clean(row["children"], depth: 1) : [] }
      end
    end

    def ensure_all!
      HANDLES.each { |handle, title| create_with(title:).find_or_create_by!(handle:) }
    end
  end

  def to_param = handle
  def tree = items.map { |row| Item.new(row["label"], row["url"], row["children"].map { |child| Item.new(child["label"], child["url"], []) }) }
end
