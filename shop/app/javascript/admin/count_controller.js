import { Controller } from "@hotwired/stimulus"

// 庫存清單的數字欄：改過才出現「存」
export default class extends Controller {
  static targets = [ "input", "save" ]

  connect() { this.changed() }
  changed() { this.saveTarget.hidden = this.inputTarget.value === this.inputTarget.defaultValue }
}
