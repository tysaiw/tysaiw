module ThemeKit
  # 讀寫版型文件。sanitize 是唯一的入口：沒宣告的區塊、欄位、選項都會被丟掉
  class Document
    MAX_SECTIONS = 25

    Section = Data.define(:id, :type, :hidden, :settings, :blocks) do
      def [](key) = settings[key.to_s]
      def definition = ThemeKit.section_type(type)
      def visible_blocks = blocks.reject(&:hidden)
      def label = definition.label
    end

    Block = Data.define(:id, :type, :hidden, :settings) do
      def [](key) = settings[key.to_s]
    end

    class << self
      def load(data) = new(data["schema"] == ThemeKit.schema_version ? data : sanitize(data))

      def sanitize(raw)
        raw = raw.is_a?(Hash) ? raw.deep_stringify_keys : {}
        used_ids = Set.new
        {
          "schema" => ThemeKit.schema_version,
          "tokens" => Tokens.sanitize(raw["tokens"]),
          "groups" => GROUPS.to_h do |group, types|
            given = Array.wrap(raw.dig("groups", group)).grep(Hash)
            [ group, types.map { |type| section(given.find { |row| row["type"] == type } || { "type" => type }, used_ids) } ]
          end,
          "templates" => TEMPLATES.keys.to_h { |template| [ template, template_sections(raw.dig("templates", template), template, used_ids) ] }
        }
      end

      private
        def template_sections(rows, template, used_ids)
          counts = Hash.new(0)
          sections = Array.wrap(rows).grep(Hash).filter_map do |row|
            type = ThemeKit.section_type(row["type"])
            next unless type&.allowed_on?(template) && (counts[type.key] += 1) <= type.limit

            section(row, used_ids)
          end
          # 頁面主體一定要在，不然商品頁就沒有購買按鈕了
          Library.for_template(template).select(&:required?).each do |type|
            sections.unshift(section({ "type" => type.key }, used_ids)) if sections.none? { |existing| existing["type"] == type.key }
          end
          sections.first(MAX_SECTIONS)
        end

        def section(row, used_ids)
          type = ThemeKit.section_type(row["type"])
          {
            "id" => unique_id(row["id"], used_ids), "type" => type.key, "hidden" => row["hidden"] == true,
            "settings" => settings(type.fields, row["settings"]),
            "blocks" => blocks(type, row["blocks"], used_ids)
          }
        end

        def blocks(type, rows, used_ids)
          return [] unless type.blocks?

          counts = Hash.new(0)
          # 沒給項目時，把只能放一個的項目都放上（例如商品頁的名稱、購買、說明）
          rows = type.blocks.values.select { |block| block.limit == 1 }.map { |block| { "type" => block.key } } unless rows.is_a?(Array)
          rows.grep(Hash).filter_map do |row|
            block = type.blocks[row["type"].to_s]
            next unless block && (counts[block.key] += 1) <= block.limit

            { "id" => unique_id(row["id"], used_ids), "type" => block.key, "hidden" => row["hidden"] == true, "settings" => settings(block.fields, row["settings"]) }
          end.first(type.block_limit)
        end

        def settings(fields, raw)
          raw = raw.is_a?(Hash) ? raw : {}
          fields.to_h { |field| [ field.key, field.coerce(raw[field.key]) ] }
        end

        def unique_id(value, used_ids)
          id = value.to_s[/\A[a-z0-9]{4,16}\z/]
          id = ThemeKit.new_id while id.nil? || used_ids.include?(id)
          used_ids << id
          id
        end
    end

    attr_reader :data

    def initialize(data)
      @data = data
    end

    def tokens = data.fetch("tokens")
    def group(name) = wrap(data.dig("groups", name))
    def template(name) = wrap(data.dig("templates", name))

    # 這份版型用到的圖片，一次查出來
    def image_ids = collect_values("image")
    def record_ids(kind) = collect_values(kind)

    private
      def wrap(rows)
        Array(rows).map do |row|
          blocks = row["blocks"].map { |block| Block.new(id: block["id"], type: block["type"], hidden: block["hidden"], settings: block["settings"]) }
          Section.new(id: row["id"], type: row["type"], hidden: row["hidden"], settings: row["settings"], blocks:)
        end
      end

      def collect_values(kind)
        rows = data["groups"].values.flatten(1) + data["templates"].values.flatten(1)
        rows.flat_map do |row|
          type = ThemeKit.section_type(row["type"])
          own = type.fields.select { |field| field.type.to_s == kind }.map { |field| row["settings"][field.key] }
          nested = row["blocks"].flat_map { |block| type.blocks[block["type"]].fields.select { |field| field.type.to_s == kind }.map { |field| block["settings"][field.key] } }
          own + nested
        end.compact.uniq
      end
  end
end
