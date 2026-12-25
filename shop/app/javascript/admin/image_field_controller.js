import { Controller } from "@hotwired/stimulus"
import { pickMedia } from "admin/media_picker"
import { el } from "admin/dialogs"

// 單張圖片欄位
export default class extends Controller {
  static targets = [ "input", "preview", "remove" ]

  async pick() {
    const [ asset ] = await pickMedia()
    if (asset) this.set(asset.id, asset.thumb)
  }

  clear() { this.set("", null) }

  set(id, thumb) {
    this.inputTarget.value = id
    this.previewTarget.replaceChildren(thumb ? el("img", { src: thumb, alt: "" }) : "沒有圖片")
    this.removeTarget.hidden = !thumb
    this.inputTarget.dispatchEvent(new Event("change", { bubbles: true }))
  }
}
