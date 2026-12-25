import { Controller } from "@hotwired/stimulus"

// 依照選項顯示或隱藏區塊：<input data-action="switch#update"> 搭配 data-switch-when="值1 值2"
export default class extends Controller {
  static targets = [ "input", "panel" ]

  connect() { this.update() }

  update() {
    const input = this.inputTargets.find((candidate) => candidate.type === "radio" ? candidate.checked : true)
    const value = !input ? "" : (input.type === "checkbox" ? String(input.checked) : input.value)
    this.panelTargets.forEach((panel) => { panel.hidden = !panel.dataset.switchWhen.split(" ").includes(value) })
  }
}
