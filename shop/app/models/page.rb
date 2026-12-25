class Page < ApplicationRecord
  include Sluggable

  normalizes :title, :seo_title, :seo_description, with: ->(value) { value.strip }
  before_save { self.body = RichText.sanitize(body) }

  validates :title, presence: true, length: { maximum: 80 }
  validates :body, length: { maximum: 200_000 }
  validates :seo_title, length: { maximum: 120 }
  validates :seo_description, length: { maximum: 300 }

  scope :published, -> { where(published: true) }
end
