import { Controller } from "@hotwired/stimulus"

// 列表勾選。勾了才出現批次動作列
export default class extends Controller {
  static targets = [ "all", "row", "bar", "count" ]

  connect() { this.refresh() }

  toggleAll() {
    this.rowTargets.forEach((box) => { box.checked = this.allTarget.checked })
    this.refresh()
  }

  refresh() {
    const chosen = this.rowTargets.filter((box) => box.checked).length
    this.barTarget.hidden = chosen === 0
    this.countTarget.textContent = `選了 ${chosen} 件`
    this.allTarget.checked = chosen > 0 && chosen === this.rowTargets.length
    this.allTarget.indeterminate = chosen > 0 && chosen < this.rowTargets.length
  }
}
