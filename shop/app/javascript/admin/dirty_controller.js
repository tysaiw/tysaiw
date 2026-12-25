import { Controller } from "@hotwired/stimulus"

// 表單改了還沒存就要離開時，先問一聲
export default class extends Controller {
  connect() {
    this.dirty = false
    this.warn = (event) => { if (this.dirty) event.preventDefault() }
    this.visit = (event) => { if (this.dirty && !window.confirm("還沒儲存，確定要離開？")) event.preventDefault() }
    window.addEventListener("beforeunload", this.warn)
    document.addEventListener("turbo:before-visit", this.visit)
  }

  disconnect() {
    window.removeEventListener("beforeunload", this.warn)
    document.removeEventListener("turbo:before-visit", this.visit)
  }

  mark() { this.dirty = true }
  clear() { this.dirty = false }
}
