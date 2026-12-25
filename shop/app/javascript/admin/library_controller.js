import { Controller } from "@hotwired/stimulus"
import { Turbo } from "@hotwired/turbo-rails"
import { uploadFiles } from "admin/media_picker"

// 圖片頁的上傳區
export default class extends Controller {
  static targets = [ "file", "drop", "state" ]

  choose() { this.upload(this.fileTarget.files) }
  over(event) { event.preventDefault(); this.dropTarget.classList.add("is-over") }
  leave() { this.dropTarget.classList.remove("is-over") }
  drop(event) { event.preventDefault(); this.leave(); this.upload(event.dataTransfer.files) }

  async upload(files) {
    if (!files.length) return

    const problems = []
    this.stateTarget.textContent = `正在上傳 ${files.length} 個檔案`
    const uploaded = await uploadFiles(files, (message) => problems.push(message))
    if (problems.length) this.stateTarget.textContent = problems.join("；")
    if (uploaded.length && !problems.length) Turbo.visit(window.location.href, { action: "replace" })
  }
}
