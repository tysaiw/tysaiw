module ThemeKit
  # 一個設定欄位。coerce 會把任何輸入轉成合法的值，不合法就用預設值
  class Field
    TYPES = %i[text textarea richtext image link select range toggle color product collection menu].freeze

    attr_reader :key, :type, :label, :hint, :default, :options, :min, :max, :step, :unit, :max_length

    def initialize(key, type, label, default: nil, hint: nil, options: nil, min: nil, max: nil, step: 1, unit: nil, max_length: nil)
      raise ArgumentError, "未知的欄位類型 #{type}" unless TYPES.include?(type)

      @key = key.to_s
      @type = type
      @label = label
      @hint = hint
      @options = options&.transform_keys(&:to_s)
      @min, @max, @step, @unit = min, max, step, unit
      @max_length = max_length || { text: 120, textarea: 600, richtext: 20_000 }[type]
      @default = default.nil? ? blank_value : default
    end

    def coerce(value)
      return default if value.nil?

      case type
      when :text then string(value).squish.first(max_length)
      when :textarea then string(value).gsub(/\r\n?/, "\n").strip.first(max_length)
      when :richtext then RichText.sanitize(string(value).first(max_length))
      when :image then string(value)[/\A[a-z0-9]{16}\z/]
      when :link then SafeUrl.clean(string(value).first(500))
      when :select then options.key?(value.to_s) ? value.to_s : default
      when :range then snap(value)
      when :toggle then ActiveModel::Type::Boolean.new.cast(value) || false
      when :color then string(value).downcase[/\A#[0-9a-f]{6}\z/] || default
      when :product, :collection then Integer(value, exception: false)&.then { |id| id if id.positive? }
      when :menu then string(value)[/\A[a-z0-9-]{1,40}\z/] || default
      end
    end

    # 給後台編輯器產生表單
    def to_schema
      { key:, type:, label:, hint:, default:, options: options&.to_a, min:, max:, step:, unit:, max_length: }.compact
    end

    private
      def string(value) = value.is_a?(String) || value.is_a?(Numeric) || value.is_a?(Symbol) ? value.to_s.scrub("").delete("\u0000") : ""

      def snap(value)
        number = Float(value, exception: false)
        return default unless number&.finite?

        (min + ((number.clamp(min, max) - min) / step).round * step).clamp(min, max).to_i
      end

      def blank_value
        case type
        when :text, :textarea, :richtext, :link, :menu then ""
        when :toggle then false
        when :range then min
        when :select then options.keys.first
        end
      end
  end
end
