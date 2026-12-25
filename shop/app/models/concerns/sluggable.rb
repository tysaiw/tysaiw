# 網址代稱。中文標題會保留中文，瀏覽器與搜尋結果都會正常顯示。
module Sluggable
  extend ActiveSupport::Concern

  FORMAT = /\A[\p{Han}\p{Hiragana}\p{Katakana}\p{Bopomofo}a-z0-9]+(?:-[\p{Han}\p{Hiragana}\p{Katakana}\p{Bopomofo}a-z0-9]+)*\z/

  included do
    normalizes :slug, with: ->(value) { Sluggable.slugify(value) }
    before_validation :assign_slug
    validates :slug, presence: true, uniqueness: true, length: { maximum: 80 }, format: { with: FORMAT, message: "只能用中英文、數字與連字號" }
  end

  def self.slugify(value)
    value.to_s.unicode_normalize(:nfkc).downcase
      .gsub(/[^\p{Han}\p{Hiragana}\p{Katakana}\p{Bopomofo}a-z0-9]+/, "-").gsub(/\A-+|-+\z/, "").first(80).gsub(/-+\z/, "")
  end

  def to_param = slug_in_database || slug

  private
    def assign_slug
      return if slug.present?

      base = Sluggable.slugify(title).presence || SecureRandom.alphanumeric(8).downcase
      self.slug = base
      suffix = 2
      while self.class.where(slug: slug).where.not(id: id).exists?
        self.slug = "#{base.first(74)}-#{suffix}"
        suffix += 1
      end
    end
end
