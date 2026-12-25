# 版型編輯器打開時需要的所有資料，一次放進頁面
class ThemeEditorState
  def initialize(theme, view:)
    @theme = theme
    @view = view
  end

  def as_json(*)
    document = @theme.draft_document
    {
      id: @theme.id, name: @theme.name, live: @theme.live?, lock_version: @theme.lock_version, unpublished: @theme.unpublished_changes?,
      document: document.data, samples:, palettes:, menus: Menu.order(:id).map { |menu| [ menu.handle, menu.title ] },
      schema: {
        sections: ThemeKit::Library.sections.transform_values(&:to_schema), tokens: ThemeKit::Tokens.schema,
        templates: ThemeKit::TEMPLATES, max_sections: ThemeKit::Document::MAX_SECTIONS
      },
      media: MediaAsset.where(public_id: document.image_ids).includes(file_attachment: :blob).to_h { |asset| [ asset.public_id, @view.media_payload(asset) ] },
      products: titles(Product, document.record_ids("product")), collections: titles(Collection, document.record_ids("collection")),
      urls: {
        draft: @view.draft_admin_theme_path(@theme), publish: @view.publish_admin_theme_path(@theme)
      }
    }
  end

  private
    # 每種頁面挑一個實際的頁面來預覽，沒有的話編輯器會說明要先建立什麼
    def samples
      {
        home: @view.root_path,
        product: sample(Product.on_sale.where(kind: "standard").newest.first || Product.kept.where(kind: "standard").newest.first) { |record| @view.product_path(record) },
        artwork: sample(Product.on_sale.artworks.newest.first || Product.kept.artworks.newest.first) { |record| @view.product_path(record) },
        collection: sample(Collection.published.ordered.first) { |record| @view.collection_path(record) } || @view.collection_path("all"),
        page: sample(Page.published.order(:title).first) { |record| @view.page_path(record) }
      }
    end

    def sample(record) = record && yield(record)
    def titles(model, ids) = model.where(id: ids).pluck(:id, :title).to_h

    def palettes
      keys = ThemeKit::Tokens::FIELDS.select { |field| field.type == :color }.map(&:key)
      ThemeKit::Presets.all.map { |preset| { name: preset.name, colors: preset.tokens.slice(*keys) } }
    end
end
