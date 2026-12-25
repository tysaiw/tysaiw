# 後台表單。input 一次產生標籤、欄位、說明與錯誤訊息，報讀軟體需要的屬性也一併接好
class AdminFormBuilder < ActionView::Helpers::FormBuilder
  CONTROLS = {
    text: :text_field, email: :email_field, password: :password_field, number: :number_field, area: :text_area,
    datetime: :datetime_local_field, date: :date_field, tel: :telephone_field
  }.freeze

  def input(name, text = nil, as: :text, hint: nil, unit: nil, css: nil, choices: nil, **options)
    error = error_for(name)
    hint_id, error_id = ("#{field_id(name)}_hint" if hint), ("#{field_id(name)}_error" if error)
    options[:aria] = { describedby: [ hint_id, error_id ].compact.join(" ").presence, invalid: (true if error) }.compact.merge(options[:aria] || {})
    options[:include_seconds] = false if as == :datetime

    control = choices ? select(name, choices, options.extract!(:include_blank, :selected, :disabled), options) : public_send(CONTROLS.fetch(as), name, options)
    control = template.tag.span(class: "with-unit") { control + template.tag.span(unit, class: "with-unit__unit") } if unit
    parts = [ label(name, text), control ]
    parts << template.tag.p(hint, id: hint_id, class: "field__hint") if hint
    parts << template.tag.p(error, id: error_id, class: "field__error") if error
    template.tag.div(template.safe_join(parts), class: [ "field", css, ("field--error" if error) ])
  end

  def check(name, text, hint: nil, **options)
    template.tag.label(class: "check") do
      check_box(name, options) + template.tag.span { template.safe_join([ text, (template.tag.small(hint) if hint) ].compact) }
    end
  end

  # 一排單選按鈕：{ 值 => 名稱 } 或 { 值 => [名稱, 說明] }
  def choices(name, legend, options, css: nil, **html)
    template.tag.fieldset(class: [ "choices", css ]) do
      rows = options.map do |value, (text, hint)|
        template.tag.label(class: "check") { radio_button(name, value, html) + template.tag.span { template.safe_join([ text, (template.tag.small(hint) if hint) ].compact) } }
      end
      template.tag.legend(legend) + template.safe_join(rows)
    end
  end

  # Trix 編輯器。內容存檔時由 RichText 過濾
  def rich(name, text = nil, hint: nil)
    id = field_id(name)
    template.tag.div(class: "field", data: { controller: "rich-text" }) do
      template.safe_join([
        label(name, text), hidden_field(name, id: "#{id}_input"),
        template.content_tag("trix-editor", "", id:, input: "#{id}_input", class: "rich", data: { rich_text_target: "editor" }, aria: { label: text }),
        (template.tag.p(hint, class: "field__hint") if hint)
      ].compact)
    end
  end

  # 從圖庫挑一張圖
  def image(name, text, asset:, hint: nil)
    template.render("admin/shared/image_field", name: field_name(name), text:, asset:, hint:)
  end

  def errors_summary
    template.render("shared/form_errors", record: object) if object.respond_to?(:errors)
  end

  def save(text = "儲存", **options)
    template.tag.button(text, type: "submit", class: "button", **options)
  end

  private
    def template = @template

    def error_for(name)
      return unless object.respond_to?(:errors)

      object.errors.full_messages_for(name).first
    end
end
