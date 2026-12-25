# 一套版型。draft 是編輯中的內容，published 是顧客看到的內容，同時間只有一套是上線的
class Theme < ApplicationRecord
  KEEP_VERSIONS = 40
  MAX_DOCUMENT_BYTES = 400.kilobytes

  has_many :theme_versions, -> { order(id: :desc) }, dependent: :delete_all

  normalizes :name, with: ->(value) { value.strip }
  validates :name, presence: true, length: { maximum: 40 }
  before_destroy { throw(:abort) if live? }

  scope :ordered, -> { order(live: :desc, updated_at: :desc) }

  class << self
    def live = find_by(live: true)

    def create_from_preset!(key, name: nil)
      document = ThemeKit::Presets.document(key)
      create!(name: name.presence || ThemeKit::Presets.find(key).name, draft: document, published: document, published_at: Time.current)
    end

    # 沒有上線的版型時（例如剛安裝好），用預設的第一套
    def current_document
      theme = live
      theme ? theme.published_document : ThemeKit::Document.new(ThemeKit::Presets.document("plaster"))
    end
  end

  def draft_document = ThemeKit::Document.load(draft)
  def published_document = ThemeKit::Document.load(published)
  def unpublished_changes? = draft.except("schema") != published.except("schema")

  def save_draft!(raw, expected_version:)
    self.lock_version = expected_version
    self.draft = ThemeKit::Document.sanitize(raw)
    save!
  end

  def publish!(user:, note: "")
    transaction do
      document = ThemeKit::Document.sanitize(draft)
      update!(draft: document, published: document, published_at: Time.current)
      theme_versions.create!(document:, user:, note: note.to_s.first(100), created_at: Time.current)
      theme_versions.offset(KEEP_VERSIONS).pluck(:id).then { |ids| ThemeVersion.where(id: ids).delete_all }
    end
  end

  def discard_draft! = update!(draft: published)

  def activate!
    transaction do
      Theme.lock.where(live: true).where.not(id: id).each { |other| other.update!(live: false) }
      update!(live: true)
    end
  end

  # 還原成草稿，確認過再發佈
  def restore!(version) = update!(draft: ThemeKit::Document.sanitize(version.document))

  def duplicate!
    self.class.create!(name: "#{name.first(36)} 副本", draft:, published:, published_at:)
  end
end
