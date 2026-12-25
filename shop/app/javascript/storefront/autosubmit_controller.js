import { Controller } from "@hotwired/stimulus"

// 改了欄位就送出，並把「套用」按鈕收起來
export default class extends Controller {
  static targets = [ "button" ]

  connect() {
    this.buttonTargets.forEach((button) => { button.hidden = true })
    this.submit = () => {
      clearTimeout(this.timer)
      this.timer = setTimeout(() => this.element.requestSubmit(), 250)
    }
    this.element.addEventListener("change", this.submit)
  }

  disconnect() {
    clearTimeout(this.timer)
    this.element.removeEventListener("change", this.submit)
  }
}
