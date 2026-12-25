import { Controller } from "@hotwired/stimulus"

// 選規格時更新價格、庫存、圖片，以及空間示意圖裡的作品大小
export default class extends Controller {
  static targets = [ "data", "option", "price", "compare", "stock", "submit", "quantity", "image" ]

  connect() {
    this.variants = this.hasDataTarget ? JSON.parse(this.dataTarget.textContent) : []
    if (this.hasOptionTarget) this.select()
  }

  select() {
    if (!this.hasOptionTarget) return

    const chosen = this.optionTargets.filter((option) => option.checked).sort((a, b) => a.dataset.index - b.dataset.index).map((option) => option.value)
    const variant = this.variants.find((candidate) => candidate.options.every((value, index) => value === chosen[index]))
    this.markUnavailable(chosen)
    this.show(variant)
  }

  // 其他選項不變時，這個值組不出有庫存的規格就畫上刪除線
  markUnavailable(chosen) {
    this.optionTargets.forEach((option) => {
      const wanted = chosen.with ? chosen.with(Number(option.dataset.index), option.value) : chosen.map((value, index) => index === Number(option.dataset.index) ? option.value : value)
      const match = this.variants.find((candidate) => candidate.options.every((value, index) => value === wanted[index]))
      option.parentElement.classList.toggle("option--unavailable", !match?.available)
    })
  }

  show(variant) {
    const available = Boolean(variant?.available)
    this.submitTarget.disabled = !available
    this.submitTarget.textContent = available ? "放進購物車" : (variant ? "已售完" : "沒有這個組合")
    this.stockTarget.textContent = variant?.low ? `剩 ${variant.low} 件` : ""
    if (!variant) return

    this.priceTarget.textContent = variant.price
    this.compareTarget.hidden = !variant.compare
    this.compareTarget.textContent = variant.compare || ""
    if (this.hasQuantityTarget) {
      this.quantityTarget.max = Math.max(variant.max, 1)
      if (Number(this.quantityTarget.value) > variant.max) this.quantityTarget.value = Math.max(variant.max, 1)
    }
    if (variant.image) this.lead(variant.image)
    if (variant.width && variant.height) this.hang(variant.width, variant.height)
  }

  // 把這個規格的圖移到最前面；沒有對應的圖就維持原樣
  lead(publicId) {
    const match = this.imageTargets.find((image) => image.dataset.media === publicId)
    if (!match) return

    this.imageTargets.forEach((image) => image.classList.toggle("is-leading", image === match))
    match.parentElement.scrollTo({ left: 0 })
  }

  hang(width, height) {
    const room = document.querySelector("[data-room]")
    if (!room) return

    const x = Number(room.dataset.centerX) - width / 2
    const y = Number(room.dataset.centerY) - height / 2
    room.querySelectorAll("[data-room-part]").forEach((part) => {
      const shadow = part.dataset.roomPart === "shadow"
      part.setAttribute("x", x + (shadow ? 1 : 0))
      part.setAttribute("y", y + (shadow ? 5 : 0))
      part.setAttribute("width", width)
      part.setAttribute("height", height)
    })
    const label = document.querySelector("[data-room-label]")
    if (label) label.textContent = `${height} × ${width} cm`
  }
}
