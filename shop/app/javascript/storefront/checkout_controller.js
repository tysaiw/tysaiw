import { Controller } from "@hotwired/stimulus"

const currency = (amount) => `NT$${amount.toLocaleString("en-US")}`

// 結帳頁：選配送方式就重算金額、選縣市就篩鄉鎮市區、依發票類型顯示欄位。
// 這裡的金額只是顯示用，伺服器會重新計算並比對
export default class extends Controller {
  static targets = [ "shipping", "address", "city", "district", "invoice", "fee", "total", "expected", "submit" ]
  static values = { subtotal: Number, blocked: Boolean }

  connect() {
    this.groups = this.hasDistrictTarget ? Array.from(this.districtTarget.querySelectorAll("optgroup")) : []
    this.submitLabel = this.submitTarget.textContent
    this.unlock = () => {
      this.submitTarget.disabled = this.blockedValue
      this.submitTarget.textContent = this.submitLabel
    }
    window.addEventListener("pageshow", this.unlock)
    this.filterDistricts()
    this.refresh()
  }

  disconnect() { window.removeEventListener("pageshow", this.unlock) }

  refresh() {
    const shipping = this.shippingTargets.find((input) => input.checked)
    if (shipping) {
      const fee = Number(shipping.dataset.fee)
      this.feeTarget.textContent = fee === 0 ? "免運" : currency(fee)
      this.totalTarget.textContent = currency(this.subtotalValue + fee)
      this.expectedTarget.value = this.subtotalValue + fee
      this.addressTarget.hidden = shipping.dataset.address === "false"
    }
    const invoice = this.invoiceTargets.find((input) => input.checked)?.value
    this.element.querySelectorAll("[data-invoice]").forEach((field) => { field.hidden = field.dataset.invoice !== invoice })
  }

  filterDistricts() {
    if (!this.hasDistrictTarget) return

    const city = this.cityTarget.value
    const current = this.districtTarget.value
    const group = this.groups.find((candidate) => candidate.label === city)
    this.groups.forEach((candidate) => candidate.remove())
    if (group) this.districtTarget.append(group)
    this.districtTarget.disabled = !group
    if (!group || !Array.from(group.children).some((option) => option.value === current)) this.districtTarget.value = ""
  }

  // 避免連按兩次送出
  lock(event) {
    if (event.defaultPrevented) return
    setTimeout(() => {
      this.submitTarget.disabled = true
      this.submitTarget.textContent = "處理中…"
    })
  }
}
