module ThemeKit
  # 一種區塊的宣告：有哪些設定、可以放哪些小項目、可以用在哪些頁面
  class SectionType
    BlockType = Data.define(:key, :label, :fields, :limit)

    attr_reader :key, :label, :summary, :templates, :limit, :fields, :blocks, :block_limit, :starter

    # starter：在編輯器新增這種區塊時先放進去的內容，免得加進來是一片空白
    def initialize(key, label, on:, summary: "", limit: 10, required: false, styled: true, block_limit: 16, starter: {}, &definition)
      @key = key.to_s
      @label = label
      @summary = summary
      @templates = on == :all ? TEMPLATES.keys : Array(on).map(&:to_s)
      @limit = limit
      @required = required
      @block_limit = block_limit
      @starter = starter
      @fields = []
      @blocks = {}
      instance_eval(&definition) if definition
      add_style_fields if styled
      freeze
    end

    def required? = @required
    def blocks? = blocks.any?
    def allowed_on?(template) = templates.include?(template)

    def field(key, type, label, **options)
      fields << Field.new(key, type, label, **options)
    end

    def block(key, label, limit: 16, &definition)
      collector = FieldCollector.new
      collector.instance_eval(&definition) if definition
      blocks[key.to_s] = BlockType.new(key: key.to_s, label:, fields: collector.fields, limit:)
    end

    def to_schema
      {
        key:, label:, summary:, templates:, limit:, required: required?, block_limit:, starter:, fields: fields.map(&:to_schema),
        blocks: blocks.values.map { |type| { key: type.key, label: type.label, limit: type.limit, fields: type.fields.map(&:to_schema) } }
      }
    end

    class FieldCollector
      attr_reader :fields

      def initialize = @fields = []
      def field(key, type, label, **options) = @fields << Field.new(key, type, label, **options)
    end

    private
      def add_style_fields
        field :tone, :select, "底色", options: { wall: "牆面", panel: "淺色塊", ink: "反白", accent: "強調色" }, default: "wall"
        field :space, :select, "上下留白", options: { none: "無", s: "小", m: "中", l: "大" }, default: "m"
      end
  end
end
