import { Controller } from "@hotwired/stimulus"
import { pickRecord } from "admin/media_picker"
import { sortable, shift } from "admin/sortable"
import { el, iconButton } from "admin/dialogs"

// 系列裡的商品：加入、排序、移除
export default class extends Controller {
  static targets = [ "data", "list" ]
  static values = { name: String }

  connect() {
    this.listTarget.replaceChildren(...JSON.parse(this.dataTarget.textContent).map((record) => this.build(record)))
    sortable(this.listTarget, { item: "li", handle: ".handle", onChange: () => this.changed() })
  }

  async pick() {
    const existing = new Set([ ...this.listTarget.children ].map((node) => node.dataset.id))
    const chosen = await pickRecord("products", { multiple: true, title: "加入商品" })
    this.listTarget.append(...chosen.filter((record) => !existing.has(String(record.id))).map((record) => this.build(record)))
    if (chosen.length) this.changed()
  }

  build(record) {
    const node = el("li", { "data-id": record.id }, el("span", { class: "handle", "aria-hidden": "true" }), el("input", { type: "hidden", name: this.nameValue, value: record.id }),
      el("span", { class: "thumb" }, record.thumb ? el("img", { src: record.thumb, alt: "" }) : ""), el("span", { class: "grow" }, record.title, el("small", { class: "muted" }, `　${record.note || ""}`)),
      iconButton("up", `把${record.title}往前移`, () => { if (shift(node, -1)) this.changed() }), iconButton("down", `把${record.title}往後移`, () => { if (shift(node, 1)) this.changed() }), iconButton("close", `移除${record.title}`, () => { node.remove(); this.changed() }))
    return node
  }

  changed() { this.element.dispatchEvent(new Event("change", { bubbles: true })) }
}
