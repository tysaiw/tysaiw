import { Controller } from "@hotwired/stimulus"

// 付款頁剛導回時，每隔幾秒確認一次結果，最多兩分鐘
export default class extends Controller {
  static values = { url: String }

  connect() {
    this.attempts = 0
    this.timer = setInterval(() => this.check(), 4000)
  }

  disconnect() { clearInterval(this.timer) }

  async check() {
    if (++this.attempts > 30) return clearInterval(this.timer)
    if (document.hidden) return

    const response = await fetch(this.urlValue, { headers: { Accept: "application/json" } }).catch(() => null)
    if (!response?.ok) return
    const { state, paid } = await response.json()
    if (state !== "awaiting_payment") {
      const url = new URL(window.location.href)
      if (paid) url.searchParams.set("paid", "1")
      window.location.replace(url)
    }
  }
}
