import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static targets = [ "value", "button" ]

  async copy() {
    try {
      await navigator.clipboard.writeText(this.valueTarget.textContent.trim())
      this.say("已複製")
    } catch {
      const range = document.createRange()
      range.selectNodeContents(this.valueTarget)
      const selection = window.getSelection()
      selection.removeAllRanges()
      selection.addRange(range)
      this.say("已選取，請自行複製")
    }
  }

  say(message) {
    const original = this.originalText ||= this.buttonTarget.textContent
    this.buttonTarget.textContent = message
    clearTimeout(this.timer)
    this.timer = setTimeout(() => { this.buttonTarget.textContent = original }, 1600)
  }
}
