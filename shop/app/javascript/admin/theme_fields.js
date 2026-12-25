// 照伺服器給的宣告產生設定欄位。change(value) 會在每次修改時呼叫
import { el } from "admin/dialogs"
import { pickMedia, pickRecord } from "admin/media_picker"

let counter = 0
const nextId = () => `f${counter += 1}`

export function fieldNode(field, value, change, context) {
  const id = nextId()
  const node = BUILDERS[field.type](field, value ?? field.default ?? "", change, id, context)
  node.dataset.field = field.key
  if (field.hint) node.append(el("p", { class: "field__hint" }, field.hint))
  return node
}

const wrap = (field, id, ...content) => el("div", { class: "field" }, el("label", { for: id }, field.label), ...content)

const text = (field, value, change, id) => {
  const input = el("input", { type: "text", id, value, maxlength: field.max_length, oninput: () => change(input.value) })
  return wrap(field, id, input)
}

const textarea = (field, value, change, id) => {
  const input = el("textarea", { id, maxlength: field.max_length, rows: 3, oninput: () => change(input.value) })
  input.value = value
  return wrap(field, id, input)
}

const link = (field, value, change, id) => {
  const input = el("input", { type: "text", id, value, maxlength: 500, list: "link-suggestions", placeholder: "/collections/… 或 https://", autocapitalize: "none", spellcheck: "false", oninput: () => { input.setCustomValidity(""); problem.hidden = true; change(input.value.trim()) } })
  const problem = el("p", { class: "field__error", hidden: true }, "這個連結不能用。站內頁面用 / 開頭，外部網站用 https:// 開頭")
  const node = wrap(field, id, input, problem)
  // 存檔後伺服器把不合法的網址清掉了，才顯示提醒
  node.rejected = () => { problem.hidden = false }
  return node
}

const richtext = (field, value, change, id) => {
  const store = el("input", { type: "hidden", id: `${id}_store`, value })
  const editor = el("trix-editor", { id, input: `${id}_store`, class: "rich rich--small", "data-rich-text-target": "editor", "aria-label": field.label })
  const node = el("div", { class: "field", "data-controller": "rich-text" }, el("span", { class: "field__label" }, field.label), store, editor)
  let last
  node.addEventListener("trix-initialize", () => { last = editor.value })
  node.addEventListener("trix-change", () => {
    if (last === undefined || editor.value === last) return
    last = editor.value
    change(last)
  })
  return node
}

const select = (field, value, change, id) => {
  const options = field.options
  const short = options.length <= 4 && options.reduce((sum, [ , label ]) => sum + label.length, 0) <= 13
  if (!short) {
    const input = el("select", { id, onchange: () => change(input.value) }, options.map(([ key, label ]) => el("option", { value: key, selected: key === value }, label)))
    return wrap(field, id, input)
  }

  const buttons = options.map(([ key, label ]) => el("label", {}, el("input", { type: "radio", name: id, value: key, checked: key === value, onchange: () => change(key) }), el("span", {}, label)))
  return el("fieldset", { class: "field" }, el("legend", { class: "field__label" }, field.label), el("div", { class: "segmented segmented--fill" }, buttons))
}

const range = (field, value, change, id) => {
  const show = (number) => `${number}${field.unit || ""}`
  const output = el("output", { for: id }, show(value))
  const input = el("input", { type: "range", id, min: field.min, max: field.max, step: field.step, oninput: () => { output.textContent = show(input.value); change(Number(input.value)) } })
  input.value = value
  return el("div", { class: "field" }, el("div", { class: "field__row" }, el("label", { for: id, class: "field__label" }, field.label), output), input)
}

const toggle = (field, value, change, id) => {
  const input = el("input", { type: "checkbox", id, checked: value === true, onchange: () => change(input.checked) })
  return el("div", { class: "field" }, el("label", { class: "check" }, input, el("span", {}, field.label)))
}

const color = (field, value, change, id) => {
  const swatch = el("input", { type: "color", id, value, oninput: () => { code.value = swatch.value; change(swatch.value) } })
  const code = el("input", { type: "text", value, maxlength: 7, class: "mono", "aria-label": `${field.label}色碼`, spellcheck: "false", oninput: () => {
    const typed = code.value.trim().toLowerCase().replace(/^([0-9a-f]{6})$/, "#$1")
    if (/^#[0-9a-f]{6}$/.test(typed)) { swatch.value = typed; change(typed) }
  } })
  code.addEventListener("blur", () => { code.value = swatch.value })
  return el("div", { class: "field color-field" }, swatch, el("label", { for: id }, field.label), code)
}

const image = (field, value, change, id, context) => {
  const preview = el("span", { class: "image-field__preview" })
  const choose = el("button", { type: "button", id, class: "button button--plain button--small", onclick: async () => {
    const [ asset ] = await pickMedia({ title: field.label })
    if (!asset) return
    context.media[asset.public_id] = asset
    draw(asset.public_id)
    change(asset.public_id)
  } }, "選圖片")
  const remove = el("button", { type: "button", class: "link-button", onclick: () => { draw(null); change(null) } }, "移除")
  const draw = (key) => {
    const asset = key && context.media[key]
    preview.replaceChildren(asset ? el("img", { src: asset.thumb, alt: asset.alt || "" }) : "沒有圖片")
    choose.textContent = asset ? "換一張" : "選圖片"
    remove.hidden = !asset
  }
  draw(value)
  return el("div", { class: "field" }, el("span", { class: "field__label" }, field.label), el("div", { class: "image-field" }, preview, el("div", { class: "actions" }, choose, remove)))
}

const record = (kind, noun) => (field, value, change, id, context) => {
  const name = el("strong", {})
  const choose = el("button", { type: "button", id, class: "button button--plain button--small", onclick: async () => {
    const [ chosen ] = await pickRecord(kind, { title: `選${noun}` })
    if (!chosen) return
    context[kind][chosen.id] = chosen.title
    draw(chosen.id)
    change(chosen.id)
  } }, "選擇")
  const clear = el("button", { type: "button", class: "link-button", onclick: () => { draw(null); change(null) } }, "清除")
  const draw = (key) => {
    name.textContent = key ? (context[kind][key] || `已刪除的${noun}`) : "沒有指定"
    name.className = key ? "" : "muted"
    clear.hidden = !key
  }
  draw(value)
  return el("div", { class: "field" }, el("span", { class: "field__label" }, field.label), el("div", { class: "record-field" }, name, choose, clear))
}

const menu = (field, value, change, id, context) => {
  const input = el("select", { id, onchange: () => change(input.value) }, el("option", { value: "", selected: !value }, "不顯示"), context.menus.map(([ key, title ]) => el("option", { value: key, selected: key === value }, title)))
  return wrap(field, id, input)
}

const BUILDERS = { text, textarea, richtext, link, select, range, toggle, color, image, menu, product: record("products", "商品"), collection: record("collections", "系列") }

// WCAG 對比值
export function contrast(one, two) {
  const [ light, dark ] = [ one, two ].map(luminance).sort((a, b) => b - a)
  return (light + 0.05) / (dark + 0.05)
}

function luminance(hex) {
  const [ red, green, blue ] = [ 1, 3, 5 ].map((at) => parseInt(hex.slice(at, at + 2), 16) / 255).map((c) => c <= 0.04045 ? c / 12.92 : ((c + 0.055) / 1.055) ** 2.4)
  return 0.2126 * red + 0.7152 * green + 0.0722 * blue
}
