import { Controller } from "@hotwired/stimulus"
import { pickMedia, uploadFiles } from "admin/media_picker"
import { sortable, shift } from "admin/sortable"
import { el, iconButton } from "admin/dialogs"

// 商品圖片：從圖庫挑、拖檔案進來上傳、拖曳排序。第一張是首圖
export default class extends Controller {
  static targets = [ "data", "list", "drop", "problem" ]
  static values = { name: String }

  connect() {
    this.listTarget.replaceChildren(...JSON.parse(this.dataTarget.textContent).map((asset) => this.build(asset)))
    sortable(this.listTarget, { item: ".image-list__item", onChange: () => this.changed() })
    this.announce = () => this.changed({ silent: true })
    document.addEventListener("variants:ready", this.announce)
    this.announce()
  }

  disconnect() { document.removeEventListener("variants:ready", this.announce) }

  async pick() { this.add(await pickMedia({ multiple: true, title: "加入圖片" })) }
  over(event) { event.preventDefault(); this.dropTarget.classList.add("is-over") }
  leave() { this.dropTarget.classList.remove("is-over") }

  async drop(event) {
    event.preventDefault()
    this.leave()
    this.problemTarget.textContent = ""
    this.add(await uploadFiles(event.dataTransfer.files, (message) => { this.problemTarget.textContent = message }))
  }

  add(assets) {
    const existing = new Set([ ...this.listTarget.children ].map((node) => node.asset.id))
    this.listTarget.append(...assets.filter((asset) => !existing.has(asset.id)).map((asset) => this.build(asset)))
    if (assets.length) this.changed()
  }

  build(asset) {
    const node = el("li", { class: "image-list__item" },
      el("input", { type: "hidden", name: this.nameValue, value: asset.id }), el("img", { src: asset.thumb, alt: asset.alt || asset.filename }),
      el("div", { class: "image-list__tools" },
        iconButton("left", "往前移", () => { if (shift(node, -1)) this.changed() }), iconButton("trash", "從這件商品移除", () => { node.remove(); this.changed() }), iconButton("right", "往後移", () => { if (shift(node, 1)) this.changed() })))
    node.asset = asset
    return node
  }

  changed({ silent = false } = {}) {
    const assets = [ ...this.listTarget.children ].map((node) => node.asset)
    this.dispatch("change", { detail: { assets }, target: document })
    if (!silent) this.element.dispatchEvent(new Event("change", { bubbles: true }))
  }
}
