import { Controller } from "@hotwired/stimulus"
import { sortable, shift } from "admin/sortable"
import { el, iconButton } from "admin/dialogs"

// 選單編輯：最多兩層，可以拖曳，也可以用按鈕移動與縮排
export default class extends Controller {
  static targets = [ "data", "list", "output" ]

  connect() {
    this.listTarget.replaceChildren(...JSON.parse(this.dataTarget.textContent).flatMap((item) => [ this.build(item, false), ...item.children.map((child) => this.build(child, true)) ]))
    sortable(this.listTarget, { item: "li", handle: ".handle", onChange: () => this.save() })
    this.save({ silent: true })
  }

  add() {
    const node = this.build({ label: "", url: "/" }, false)
    this.listTarget.append(node)
    node.querySelector("input").focus()
    this.save()
  }

  build(item, nested) {
    const save = () => this.save()
    const indent = iconButton(nested ? "left" : "right", nested ? "移回第一層" : "放進上一個項目底下", () => {
      const next = node.dataset.nested !== "1"
      if (next && !node.previousElementSibling) return
      node.replaceWith(this.build(this.read(node), next))
      this.save()
    })
    const node = el("li", { "data-nested": nested ? "1" : "0", class: nested ? "is-nested" : null }, el("span", { class: "handle", "aria-hidden": "true" }),
      el("input", { type: "text", value: item.label, maxlength: 40, placeholder: "顯示文字", "aria-label": "顯示文字", oninput: save }),
      el("input", { type: "text", value: item.url, maxlength: 500, placeholder: "/collections 或 https://", list: "link-options", "aria-label": "連結", oninput: save }),
      indent, iconButton("up", "往上移", () => { if (shift(node, -1)) this.save() }), iconButton("down", "往下移", () => { if (shift(node, 1)) this.save() }), iconButton("trash", "刪除", () => { node.remove(); this.save() }))
    return node
  }

  read(node) { const [ label, url ] = node.querySelectorAll("input"); return { label: label.value, url: url.value } }

  save({ silent = false } = {}) {
    const tree = []
    for (const node of this.listTarget.children) {
      const item = this.read(node)
      node.dataset.nested === "1" && tree.length ? tree.at(-1).children.push(item) : tree.push({ ...item, children: [] })
    }
    this.outputTarget.value = JSON.stringify(tree)
    if (!silent) this.element.dispatchEvent(new Event("change", { bubbles: true }))
  }
}
