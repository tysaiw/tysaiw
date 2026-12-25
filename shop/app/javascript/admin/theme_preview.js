// 編輯器右邊的預覽。同網域的 iframe，直接在上面加監聽，前台不需要為編輯器多載入任何程式。
// 存檔後重新抓一次頁面，只換掉有變動的區塊，捲動位置與其他區塊的狀態都留著。

const DESKTOP = 1280
const PHONE = 390

export class Preview {
  constructor({ frame, stage, themeId, onSelect, onKey, onProblem }) {
    Object.assign(this, { frame, stage, themeId, onSelect, onKey, onProblem })
    this.device = "desktop"
    this.markup = new Map()
    this.run = 0
    frame.addEventListener("load", () => this.attach())
    this.resizer = new ResizeObserver(() => this.fit())
    this.resizer.observe(stage)
  }

  disconnect() { this.resizer.disconnect() }

  open(path) {
    this.url = path && `${path}?theme_preview=${this.themeId}`
    this.markup.clear()
    this.frame.hidden = !path
    if (path) this.frame.src = this.url
  }

  setDevice(device) {
    this.device = device
    this.fit()
  }

  // 電腦版用 1280 寬的畫面縮小顯示，看到的排版才會跟真的一樣
  fit() {
    const area = this.stage.getBoundingClientRect()
    if (!area.width) return

    const phone = this.device === "mobile"
    const width = phone ? PHONE : Math.max(DESKTOP, area.width)
    const scale = Math.min(1, area.width / width)
    const margin = phone ? 20 : 0
    Object.assign(this.frame.style, {
      width: `${width}px`, height: `${(area.height - margin * 2) / scale}px`, transform: `scale(${scale})`,
      left: `${Math.max(0, (area.width - width * scale) / 2)}px`, top: `${margin}px`
    })
    this.stage.classList.toggle("is-phone", phone)
  }

  attach() {
    const doc = this.document
    if (!doc || doc.location.href === "about:blank") return
    if (!doc.querySelector("[data-theme-preview-ready]")) return this.onProblem("預覽打不開。登入可能已經過期，請重新整理這一頁。")

    this.onProblem(null)
    doc.documentElement.dataset.editing = ""
    doc.addEventListener("click", (event) => {
      if (event.target.closest("a, button[type=submit], button:not([type]), input[type=submit]")) event.preventDefault()
      const section = event.target.closest("[data-section-id]")
      if (section) this.onSelect(section.dataset.sectionId)
    }, true)
    doc.addEventListener("submit", (event) => event.preventDefault(), true)
    doc.addEventListener("keydown", (event) => this.onKey(event))
    this.mark(this.selected)
    this.remember()
  }

  get document() {
    try { return this.frame.contentDocument } catch { return null }
  }

  // 記住伺服器給的原始內容，之後才能分辨哪些區塊真的變了
  async remember() {
    const page = await this.fetchPage()
    if (page) sections(page).forEach((node) => { if (!this.markup.has(node.dataset.sectionId)) this.markup.set(node.dataset.sectionId, signature(node)) })
  }

  async fetchPage() {
    const url = this.url
    const response = await fetch(url, { headers: { Accept: "text/html" }, cache: "no-store" }).catch(() => null)
    if (url !== this.url) return null
    if (!response?.ok) { this.onProblem(response ? "這一頁暫時顯示不出來。復原剛才的修改，或重新整理再試一次。" : "連不上伺服器，請檢查網路。"); return null }
    return new DOMParser().parseFromString(await response.text(), "text/html")
  }

  async refresh() {
    if (!this.url) return
    const run = this.run += 1
    const page = await this.fetchPage()
    if (!page || run !== this.run || !this.document?.querySelector("main")) return

    this.onProblem(null)
    this.updateHead(page)
    const current = this.document
    current.body.className = page.body.className
    const [ before, after ] = [ outside(current), outside(page) ]
    this.patch(before.top, after.top, (node) => current.querySelector("main").before(node))
    this.patch(before.bottom, after.bottom, (node) => current.querySelector("main").after(node))
    this.patchMain(current.querySelector("main"), page.querySelector("main"))
    this.mark(this.selected)
  }

  updateHead(page) {
    const head = this.document.head
    for (const name of [ "fonts", "tokens" ]) {
      const [ old, fresh ] = [ head, page.head ].map((root) => root.querySelector(`link[data-theme-${name}]`))
      if (old?.getAttribute("href") === fresh?.getAttribute("href")) continue
      if (!fresh) { old.remove(); continue }

      const link = this.document.importNode(fresh, true)
      // 新樣式載好再拿掉舊的，畫面才不會閃
      link.addEventListener("load", () => old?.remove())
      old ? old.after(link) : head.querySelector("link[rel=stylesheet]").before(link)
    }
  }

  // 頁首與頁尾：順序固定，內容有變才換
  patch(existing, fresh, place) {
    const known = new Map(existing.map((node) => [ node.dataset.sectionId, node ]))
    const nodes = fresh.map((node) => {
      const old = known.get(node.dataset.sectionId)
      known.delete(node.dataset.sectionId)
      if (this.unchanged(node) && old) return old

      const copy = this.document.importNode(node, true)
      old?.replaceWith(copy)
      return copy
    })
    known.forEach((node) => node.remove())
    nodes.forEach((node, index) => {
      if (node.isConnected) return
      const next = nodes.slice(index + 1).find((other) => other.isConnected)
      next ? next.before(node) : place(node)
    })
  }

  patchMain(target, source) {
    const known = new Map([ ...target.children ].filter((node) => node.dataset.sectionId).map((node) => [ node.dataset.sectionId, node ]))
    const wanted = [ ...source.children ].map((node) => {
      const same = node.dataset.sectionId && this.unchanged(node)
      return (same && known.get(node.dataset.sectionId)) || this.document.importNode(node, true)
    })
    // 沒動到的節點留在原位，裡面的捲動位置與圖片才不會重來
    let cursor = target.firstElementChild
    const keep = new Set(wanted)
    for (const node of wanted) {
      while (cursor && !keep.has(cursor)) { const next = cursor.nextElementSibling; cursor.remove(); cursor = next }
      if (node === cursor) cursor = cursor.nextElementSibling
      else target.insertBefore(node, cursor)
    }
    while (cursor) { const next = cursor.nextElementSibling; cursor.remove(); cursor = next }
  }

  unchanged(node) {
    const fresh = signature(node)
    const same = this.markup.get(node.dataset.sectionId) === fresh
    this.markup.set(node.dataset.sectionId, fresh)
    return same
  }

  mark(id, { scroll = false } = {}) {
    this.selected = id
    const doc = this.document
    doc?.querySelectorAll(".is-selected[data-section-id]").forEach((node) => node.classList.remove("is-selected"))
    const node = id && doc?.querySelector(`[data-section-id="${id}"]`)
    if (!node) return

    node.classList.add("is-selected")
    const box = node.getBoundingClientRect()
    const visible = box.top < this.frame.clientHeight * 0.7 && box.bottom > this.frame.clientHeight * 0.3
    if (scroll && !visible) node.scrollIntoView({ block: box.height > this.frame.clientHeight ? "start" : "center", behavior: matchMedia("(prefers-reduced-motion: reduce)").matches ? "auto" : "smooth" })
  }
}

const sections = (page) => [ ...page.querySelectorAll("[data-section-id]") ]

const outside = (page) => {
  const children = [ ...page.body.children ]
  const main = children.findIndex((node) => node.tagName === "MAIN")
  const own = (list) => list.filter((node) => node.dataset.sectionId)
  return { top: own(children.slice(0, main)), bottom: own(children.slice(main + 1)) }
}

// 表單權杖每次都不同，比對前先拿掉
const signature = (node) => {
  const copy = node.cloneNode(true)
  copy.querySelectorAll("input[name=authenticity_token]").forEach((input) => input.remove())
  return copy.outerHTML
}
