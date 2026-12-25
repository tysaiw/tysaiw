import { Controller } from "@hotwired/stimulus"

// 展牆：按鈕與拖曳捲動。觸控螢幕本來就能滑，不另外處理
export default class extends Controller {
  static targets = [ "scroller", "controls" ]

  connect() {
    this.update = () => { this.controlsTarget.hidden = this.scrollerTarget.scrollWidth <= this.scrollerTarget.clientWidth + 4 }
    this.observer = new ResizeObserver(this.update)
    this.observer.observe(this.scrollerTarget)
    this.enableDragging()
  }

  disconnect() {
    this.observer.disconnect()
    this.abort?.abort()
  }

  back() { this.step(-1) }
  forward() { this.step(1) }

  step(direction) {
    this.scrollerTarget.scrollBy({ left: direction * this.scrollerTarget.clientWidth * 0.6, behavior: "smooth" })
  }

  enableDragging() {
    this.abort = new AbortController()
    const options = { signal: this.abort.signal }
    const scroller = this.scrollerTarget
    let start = null

    scroller.addEventListener("pointerdown", (event) => {
      if (event.pointerType !== "mouse" || event.button !== 0) return
      start = { x: event.clientX, left: scroller.scrollLeft, moved: false }
    }, options)
    window.addEventListener("pointermove", (event) => {
      if (!start) return
      const distance = event.clientX - start.x
      if (Math.abs(distance) > 5) start.moved = true
      if (start.moved) {
        scroller.classList.add("is-dragging")
        scroller.scrollLeft = start.left - distance
      }
    }, options)
    window.addEventListener("pointerup", () => {
      if (start?.moved) scroller.addEventListener("click", (event) => event.preventDefault(), { capture: true, once: true })
      scroller.classList.remove("is-dragging")
      start = null
    }, options)
    scroller.addEventListener("dragstart", (event) => event.preventDefault(), options)
  }
}
