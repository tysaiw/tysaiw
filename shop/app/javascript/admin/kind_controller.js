import { Controller } from "@hotwired/stimulus"

// 商品種類決定要填哪些欄位：data-kind-show="original print"
export default class extends Controller {
  static targets = [ "input", "part" ]

  connect() { this.update() }

  update() {
    const kind = this.inputTargets.find((input) => input.checked)?.value || this.inputTargets[0]?.value
    this.partTargets.forEach((part) => {
      part.hidden = !part.dataset.kindShow.split(" ").includes(kind)
      part.querySelectorAll("input, select, textarea").forEach((field) => { field.disabled = part.hidden })
    })
    this.dispatch("change", { detail: { kind }, target: document })
  }
}
