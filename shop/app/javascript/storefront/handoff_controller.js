import { Controller } from "@hotwired/stimulus"

// 自動帶去金流頁。顧客按上一頁回來時改去訂單頁，不會重送同一筆付款
export default class extends Controller {
  static values = { back: String }

  connect() {
    this.returned = (event) => { if (event.persisted) window.location.replace(this.backValue) }
    window.addEventListener("pageshow", this.returned)
    if (this.element instanceof HTMLFormElement) this.element.submit()
    else window.location.assign(this.element.href)
  }

  disconnect() { window.removeEventListener("pageshow", this.returned) }
}
