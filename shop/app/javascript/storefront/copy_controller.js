import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static targets = [ "value" ]

  connect() {
    if (navigator.clipboard) this.element.querySelectorAll("[data-action='copy#copy']").forEach((button) => { button.hidden = false })
  }

  async copy(event) {
    const value = event.currentTarget.parentElement.querySelector("[data-copy-target='value']").textContent.trim()
    await navigator.clipboard.writeText(value)
    event.currentTarget.textContent = "已複製"
  }
}
