import { Controller } from "@hotwired/stimulus"

// 把 1280 寬的首頁縮成縮圖大小
export default class extends Controller {
  connect() {
    this.observer = new ResizeObserver(([ entry ]) => { this.element.querySelector("iframe").style.transform = `scale(${entry.contentRect.width / 1280})` })
    this.observer.observe(this.element)
  }

  disconnect() { this.observer.disconnect() }
}
