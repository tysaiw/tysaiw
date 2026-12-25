import { Controller } from "@hotwired/stimulus"
import { el, iconButton } from "admin/dialogs"

const LIMIT = 100

// 規格表。填規格名稱與選項，自動組出每個組合；已經存在的組合會保留價格與庫存
export default class extends Controller {
  static targets = [ "data", "body", "track", "multiple", "toggle" ]

  connect() {
    const data = JSON.parse(this.dataTarget.textContent)
    this.kind = data.kind
    this.options = data.options.map(({ name, values }) => ({ name, values: [ ...values ] }))
    this.rows = data.variants
    this.removed = []
    this.excluded = new Set()
    this.assets = []
    this.multipleTarget.checked = this.options.length > 0
    if (this.options.length) this.combos().forEach((combo) => { if (!this.find(combo)) this.excluded.add(this.key(combo)) })
    this.onKind = ({ detail }) => { if (detail.kind !== this.kind) this.changeKind(detail.kind) }
    this.onImages = ({ detail }) => { this.assets = detail.assets; this.rows.forEach((row) => { if (row.media_asset_id && !this.asset(row)) row.media_asset_id = "" }); this.render() }
    document.addEventListener("kind:change", this.onKind)
    document.addEventListener("image-list:change", this.onImages)
    this.render()
    // 圖片區塊可能比這裡先載入，請它再報一次目前的圖片
    document.dispatchEvent(new CustomEvent("variants:ready"))
  }

  disconnect() {
    document.removeEventListener("kind:change", this.onKind)
    document.removeEventListener("image-list:change", this.onImages)
  }

  get single() { return this.kind === "original" || !this.multipleTarget.checked }
  key(values) { return values.join("\u0000") }
  find(values) { return this.rows.find((row) => this.key(row.options.slice(0, values.length)) === this.key(values)) }
  asset(row) { return this.assets.find((asset) => String(asset.id) === String(row.media_asset_id)) }

  changeKind(kind) {
    this.kind = kind
    if (kind === "original") this.collapse()
    // 複製畫多半接單才印，所以預設不追蹤庫存
    this.trackTarget.checked = kind !== "print"
    this.render()
  }

  toggle() {
    if (this.multipleTarget.checked) {
      if (!this.options.length) this.options = [ { name: this.kind === "print" ? "尺寸" : "", values: [] } ]
    } else this.collapse()
    this.render()
  }

  // 收回成單一規格，其他規格在存檔時刪除
  collapse() {
    this.options = []
    this.rows.slice(1).forEach((row) => this.discard(row))
    this.rows = this.rows.slice(0, 1).map((row) => ({ ...row, options: [] }))
    if (!this.rows.length) this.rows = [ this.blank([]) ]
    this.multipleTarget.checked = false
  }

  discard(row) { if (row.id) this.removed.push(row.id) }
  blank(options) {
    const first = this.rows[0] || {}
    return { options, price: first.price ?? "", compare_at_price: first.compare_at_price ?? "", sku: "", stock: 0, stock_seen: 0, reserved: 0, low_stock_threshold: first.low_stock_threshold ?? 2, media_asset_id: "", width_cm: "", height_cm: "", errors: [] }
  }

  combos() {
    const lists = this.options.map(({ values }) => values).filter((values) => values.length)
    return lists.length ? lists.reduce((all, values) => all.flatMap((head) => values.map((value) => [ ...head, value ])), [ [] ]) : []
  }

  rebuild() {
    const wanted = this.combos().filter((combo) => !this.excluded.has(this.key(combo))).slice(0, LIMIT)
    const kept = new Set()
    let spare = this.rows.length === 1 && !this.rows[0].options.length ? this.rows[0] : null
    const rows = wanted.map((combo) => {
      // 多加一種規格時，原本的列沿用給第一個符合的組合
      const match = this.rows.find((row) => !kept.has(row) && row.options.length && row.options.every((value, index) => value === combo[index])) || spare
      spare = null
      if (match && !kept.has(match)) { kept.add(match); match.options = combo; return match }
      return this.blank(combo)
    })
    if (rows.length) { this.rows.filter((row) => !kept.has(row)).forEach((row) => this.discard(row)); this.rows = rows }
    this.render()
    this.touch()
  }

  touch() { this.element.dispatchEvent(new Event("change", { bubbles: true })) }

  // ── 畫面 ──────────────────────────────
  render() {
    this.toggleTarget.hidden = this.kind === "original"
    const parts = [ ...this.removed.flatMap((id, index) => this.hidden(`r${index}`, { id, _destroy: "1" })) ]
    if (this.single) parts.push(this.simple(this.rows[0] ||= this.blank([])))
    else parts.push(this.optionEditor(), this.rows.some((row) => row.options.length) ? this.table() : el("p", { class: "muted" }, "先填規格名稱與選項，例如「尺寸」：S、M、L。"))
    this.bodyTarget.replaceChildren(...parts)
  }

  hidden(index, values) { return Object.entries(values).map(([ key, value ]) => el("input", { type: "hidden", name: this.name(index, key), value: value ?? "" })) }
  name(index, key) { return `product[variants_attributes][${index}][${key}]` }

  input(row, index, key, label, attributes = {}) {
    return el("input", { type: "number", min: 0, step: 1, name: this.name(index, key), value: row[key] ?? "", "aria-label": label, oninput: (event) => { row[key] = event.target.value }, ...attributes })
  }

  common(row, index) {
    return this.hidden(index, { id: row.id, option1: row.options[0], option2: row.options[1], option3: row.options[2], media_asset_id: row.media_asset_id, stock_seen: row.stock_seen, track_inventory: this.kind === "original" || this.trackTarget.checked ? "1" : "0" }).filter((field) => !(field.name.endsWith("[id]") && !field.value))
  }

  problems(row) { return row.errors?.length ? el("p", { class: "field__error" }, row.errors.join("；")) : null }

  simple(row) {
    const field = (label, control, hint) => el("label", { class: "field" }, el("span", { class: "field__label" }, label), control, hint ? el("span", { class: "field__hint" }, hint) : null)
    const original = this.kind === "original"
    const stock = original
      ? el("select", { name: this.name(0, "stock"), onchange: (event) => { row.stock = event.target.value } }, el("option", { value: 1, selected: Number(row.stock) === 1 }, "可以賣"), el("option", { value: 0, selected: Number(row.stock) === 0 }, "已售出"))
      : this.input(row, 0, "stock", "庫存")
    return el("div", { class: "stack" }, ...this.common(row, 0), this.problems(row),
      el("div", { class: "row row--2" }, field("售價（元）", this.input(row, 0, "price", "售價"), original ? "不標價的作品可以填 0" : null), field("原價（元，選填）", this.input(row, 0, "compare_at_price", "原價"), "比售價高時，會顯示劃線價")),
      el("div", { class: "row row--2" }, field("貨號（選填）", this.input(row, 0, "sku", "貨號", { type: "text", maxlength: 60 })),
        original || this.trackTarget.checked ? field(original ? "這件作品" : "庫存", stock, row.reserved ? `有 ${row.reserved} 件被未付款訂單保留` : null) : null),
      !original && this.trackTarget.checked ? el("div", { class: "row row--2" }, field("剩幾件時提醒", this.input(row, 0, "low_stock_threshold", "低庫存提醒"))) : null)
  }

  optionEditor() {
    const rows = this.options.map((option, index) => {
      const add = el("input", { type: "text", placeholder: option.values.length ? "再加一個" : "輸入後按 Enter，例如 S", maxlength: 60, "aria-label": `${option.name || "規格"}的選項` })
      const commit = () => {
        const values = add.value.split(/[,，、\n]/).map((value) => value.trim()).filter((value) => value && !option.values.includes(value))
        if (!values.length) { add.value = ""; return false }
        option.values.push(...values)
        this.rebuild()
        return true
      }
      add.addEventListener("keydown", (event) => {
        if (event.isComposing) return
        if ([ "Enter", ",", "，", "、" ].includes(event.key)) { event.preventDefault(); if (commit()) this.bodyTarget.querySelectorAll(".tag-input > input")[index]?.focus() }
        if (event.key === "Backspace" && !add.value && option.values.length) { option.values.pop(); this.rebuild(); this.bodyTarget.querySelectorAll(".tag-input > input")[index]?.focus() }
      })
      add.addEventListener("blur", commit)
      return el("div", { class: "option-row" },
        el("input", { type: "text", name: "product[option_names][]", value: option.name, maxlength: 20, placeholder: "規格名稱", "aria-label": `第 ${index + 1} 種規格的名稱`, oninput: (event) => { option.name = event.target.value } }),
        el("div", { class: "tag-input" }, ...option.values.map((value) => el("span", { class: "tag" }, value, el("button", { type: "button", "aria-label": `移除${value}`, onclick: () => { option.values = option.values.filter((other) => other !== value); this.rebuild() } }, "×"))), add),
        iconButton("trash", "移除這種規格", () => { this.options.splice(index, 1); this.options.length ? this.rebuild() : (this.collapse(), this.render(), this.touch()) }))
    })
    return el("div", { class: "stack" }, ...rows,
      this.options.length < 3 ? el("div", {}, el("button", { type: "button", class: "button button--plain button--small", onclick: () => { this.options.push({ name: "", values: [] }); this.render() } }, "再加一種規格")) : null)
  }

  table() {
    const tracked = this.trackTarget.checked, sized = this.kind === "print"
    const hidden = (text) => el("span", { class: "sr-only" }, text)
    const heads = [ hidden("圖片"), "規格", "售價", "原價", "貨號", ...(tracked ? [ "庫存", "提醒" ] : []), ...(sized ? [ "寬 cm", "高 cm" ] : []), hidden("移除") ]
    const missing = this.combos().filter((combo) => this.excluded.has(this.key(combo))).length
    const body = this.rows.filter((row) => row.options.length).map((row, index) => el("tr", {},
      el("td", {}, ...this.common(row, index), this.picture(row)),
      el("td", { class: "nowrap" }, row.options.join(" / "), row.reserved ? el("small", { class: "muted" }, `　保留 ${row.reserved}`) : null, this.problems(row)),
      el("td", {}, this.input(row, index, "price", `${row.options.join(" ")}售價`)), el("td", {}, this.input(row, index, "compare_at_price", `${row.options.join(" ")}原價`)),
      el("td", {}, this.input(row, index, "sku", `${row.options.join(" ")}貨號`, { type: "text", class: "sku", maxlength: 60 })),
      ...(tracked ? [ el("td", {}, this.input(row, index, "stock", `${row.options.join(" ")}庫存`)), el("td", {}, this.input(row, index, "low_stock_threshold", `${row.options.join(" ")}低庫存提醒`)) ] : []),
      ...(sized ? [ el("td", {}, this.input(row, index, "width_cm", `${row.options.join(" ")}寬`, { step: 0.1 })), el("td", {}, this.input(row, index, "height_cm", `${row.options.join(" ")}高`, { step: 0.1 })) ] : []),
      el("td", {}, iconButton("close", `不賣 ${row.options.join(" / ")}`, () => { this.excluded.add(this.key(row.options)); this.rebuild() }))))
    return el("div", { class: "stack" },
      el("div", { class: "table-wrap" }, el("table", { class: "variant-table" }, el("thead", {}, el("tr", {}, ...heads.map((head) => el("th", { scope: "col" }, head)))), el("tbody", {}, ...body))),
      el("div", { class: "actions" },
        el("button", { type: "button", class: "link-button", onclick: () => this.fill("price", "compare_at_price") }, "全部套用第一列的價格"),
        tracked ? el("button", { type: "button", class: "link-button", onclick: () => this.fill("stock", "low_stock_threshold") }, "全部套用第一列的庫存") : null,
        missing ? el("button", { type: "button", class: "link-button", onclick: () => { this.excluded.clear(); this.rebuild() } }, `補回 ${missing} 個沒有賣的組合`) : null))
  }

  fill(...keys) {
    this.rows.forEach((row) => keys.forEach((key) => { row[key] = this.rows[0][key] }))
    this.render()
    this.touch()
  }

  // 規格對應的圖片：每按一次換下一張商品圖
  picture(row) {
    const asset = this.asset(row)
    return el("button", { type: "button", class: "thumb", title: "按一下換圖片", "aria-label": `${row.options.join(" ")}的圖片`, disabled: !this.assets.length, onclick: () => {
      const ids = [ "", ...this.assets.map((candidate) => String(candidate.id)) ]
      row.media_asset_id = ids[(ids.indexOf(String(row.media_asset_id || "")) + 1) % ids.length]
      this.render()
      this.touch()
    } }, asset ? el("img", { src: asset.thumb, alt: "" }) : "")
  }
}
