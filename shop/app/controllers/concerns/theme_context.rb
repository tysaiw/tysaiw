# 決定這一頁用哪一份版型。有設計權限的人可以用 ?theme_preview= 看草稿
module ThemeContext
  extend ActiveSupport::Concern

  included { helper_method :theme_document, :theme_digest, :theme_preview, :preview? }

  private
    def theme_preview
      return @theme_preview if defined?(@theme_preview)

      @theme_preview = (Theme.find_by(id: params[:theme_preview].to_s) if params[:theme_preview].present? && staff? && current_user.can?(:design))
    end

    def preview? = theme_preview.present?
    def theme_document = @theme_document ||= theme_preview ? theme_preview.draft_document : Theme.current_document
    def theme_digest = Digest::SHA256.hexdigest([ theme_document.tokens, ThemeKit.schema_version ].to_json).first(12)
end
