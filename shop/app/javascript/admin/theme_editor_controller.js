import { Controller } from "@hotwired/stimulus"
import { confirmDialog, el, icon, iconButton, request } from "admin/dialogs"
import { shift, sortable } from "admin/sortable"
import { sectionGlyph } from "admin/section_glyphs"
import { contrast, fieldNode } from "admin/theme_fields"
import { Preview } from "admin/theme_preview"

// 版型編輯器。整份版型是一個 JSON 文件（this.doc），每次修改都先改它，再自動存成草稿。
// 伺服器會照宣告重新檢查一次，所以這裡不負責把關，只負責好用。
const SAVE_DELAY = 450
const MERGE_WINDOW = 1200
const HISTORY = 100
const STYLE_KEYS = [ "tone", "space" ]
const TOKEN_GROUPS = [
  [ "顏色", [ "wall", "panel", "ink", "accent", "button", "button_ink" ] ],
  [ "字型", [ "heading_font", "heading_weight", "heading_scale", "body_font", "latin_font", "base_size" ] ],
  [ "作品與版面", [ "frame", "corner", "button_shape", "density", "page_width" ] ]
]

const newId = () => Array.from(crypto.getRandomValues(new Uint8Array(8)), (byte) => "abcdefghijkmnpqrstuvwxyz23456789"[byte % 32]).join("")
const plain = (value) => new DOMParser().parseFromString(String(value || ""), "text/html").body.textContent.trim()
const shorten = (value, length = 16) => value.length > length ? `${value.slice(0, length)}…` : value

export default class extends Controller {
  static targets = [ "state", "list", "panel", "status", "history", "publish", "live", "frame", "stage", "template", "device", "tab", "problem", "discardForm", "peek" ]

  connect() {
    const state = JSON.parse(this.stateTarget.textContent)
    Object.assign(this, { schema: state.schema, urls: state.urls, samples: state.samples, palettes: state.palettes, doc: state.document, lockVersion: state.lock_version, isLive: state.live, unpublished: state.unpublished })
    this.library = { media: state.media, products: state.products, collections: state.collections, menus: state.menus }
    this.template = "home"
    this.tab = "sections"
    this.selected = null
    this.openBlocks = new Set()
    this.past = [ JSON.stringify(this.doc) ]
    this.future = []

    this.undoButton = iconButton("undo", "復原", () => this.undo())
    this.redoButton = iconButton("redo", "重做", () => this.redo())
    this.historyTarget.append(this.undoButton, this.redoButton)

    this.preview = new Preview({
      frame: this.frameTarget, stage: this.stageTarget, themeId: state.id,
      onSelect: (id) => this.select(id, { fromPreview: true }), onKey: (event) => this.shortcut(event), onProblem: (message) => this.showProblem(message)
    })
    this.onKey = (event) => this.shortcut(event)
    this.onLeave = (event) => { if (this.dirty || this.saving) event.preventDefault() }
    document.addEventListener("keydown", this.onKey)
    window.addEventListener("beforeunload", this.onLeave)
    // 在手機上編輯時，預覽直接用手機寬度
    if (window.innerWidth < 880) this.changeDevice({ currentTarget: this.deviceTargets.find((button) => button.dataset.device === "mobile") })
    this.render()
    this.showStatus()
    this.openPage()
  }

  disconnect() {
    this.preview.disconnect()
    document.removeEventListener("keydown", this.onKey)
    window.removeEventListener("beforeunload", this.onLeave)
  }

  // ── 切換 ──────────────────────────────────

  changeTemplate() {
    this.template = this.templateTarget.value
    this.selected = null
    this.render()
    this.openPage()
  }

  changeDevice({ currentTarget }) {
    this.deviceTargets.forEach((button) => button.setAttribute("aria-pressed", button === currentTarget))
    this.preview.setDevice(currentTarget.dataset.device)
  }

  changeTab({ currentTarget }) {
    this.tab = currentTarget.dataset.tab
    this.render()
    if (this.tab === "style") this.element.dataset.panel = "form"
  }

  // 手機上預覽與設定輪流顯示
  peek() {
    const showing = this.element.dataset.view === "preview"
    this.element.dataset.view = showing ? "edit" : "preview"
    this.peekTarget.textContent = showing ? "看預覽" : "回到編輯"
    this.preview.fit()
  }

  openPage() {
    const path = this.samples[this.template]
    this.preview.open(path)
    const needs = { product: "先新增一件規格商品", artwork: "先新增一件作品", page: "先公開一個頁面" }[this.template]
    this.showProblem(path ? null : `${needs}，這裡才有東西可以預覽。左邊的設定仍然可以先改。`)
  }

  select(id, { fromPreview = false } = {}) {
    if (fromPreview && id === this.selected && this.tab === "sections") return
    this.tab = "sections"
    this.selected = id
    this.render()
    this.preview.mark(id, { scroll: !fromPreview })
    if (!fromPreview) this.panelTarget.focus({ preventScroll: true })
  }

  back() {
    this.selected = null
    this.tab = "sections"
    this.render()
    this.preview.mark(null)
  }

  // ── 文件 ──────────────────────────────────

  get sections() { return this.doc.templates[this.template] }
  definition(section) { return this.schema.sections[section.type] }

  locate(id) {
    const areas = [ ...Object.values(this.doc.groups), this.sections ]
    for (const list of areas) {
      const index = list.findIndex((section) => section.id === id)
      if (index >= 0) return { list, index, section: list[index], movable: list === this.sections }
    }
    return null
  }

  // 每次修改後呼叫。同一個欄位連續打字只算一步，復原時才不會一個字一個字退
  changed(key = null) {
    const now = Date.now()
    const snapshot = JSON.stringify(this.doc)
    if (snapshot === this.past.at(-1)) return

    if (key && key === this.lastKey && now - this.lastAt < MERGE_WINDOW && this.past.length > 1) this.past[this.past.length - 1] = snapshot
    else this.past.push(snapshot)
    if (this.past.length > HISTORY) this.past.shift()
    Object.assign(this, { future: [], lastKey: key, lastAt: now })
    this.queueSave()
  }

  undo() {
    if (this.past.length < 2) return
    this.future.push(this.past.pop())
    this.restore(this.past.at(-1))
  }

  redo() {
    if (!this.future.length) return
    this.past.push(this.future.pop())
    this.restore(this.past.at(-1))
  }

  restore(snapshot) {
    this.doc = JSON.parse(snapshot)
    this.lastKey = null
    if (this.selected && !this.locate(this.selected)) this.selected = null
    this.render()
    this.queueSave(0)
  }

  shortcut(event) {
    if (!(event.metaKey || event.ctrlKey) || event.altKey) return
    const key = event.key.toLowerCase()
    if (key === "s") { event.preventDefault(); this.save() }
    if (key !== "z" && key !== "y") return
    // 正在打字時，讓輸入框自己處理復原
    if (event.target.closest?.("input[type=text], textarea, trix-editor")) return

    event.preventDefault()
    key === "y" || event.shiftKey ? this.redo() : this.undo()
  }

  // ── 存檔與發佈 ──────────────────────────────

  queueSave(delay = SAVE_DELAY) {
    this.dirty = true
    this.showStatus()
    clearTimeout(this.timer)
    this.timer = setTimeout(() => this.save(), delay)
  }

  // 同時間只有一個存檔在跑；跑的時候又改了，結束後再存一次
  async save() {
    clearTimeout(this.timer)
    if (this.saving) return this.saving.then(() => this.dirty ? this.save() : true)
    if (!this.dirty) return true

    this.dirty = false
    this.saving = this.send()
    this.showStatus()
    const saved = await this.saving
    this.saving = null
    this.showStatus()
    if (saved) this.preview.refresh()
    return saved && this.dirty ? this.save() : saved
  }

  async send() {
    try {
      const result = await request(this.urls.draft, { method: "PATCH", body: { document: this.doc, lock_version: this.lockVersion } })
      this.accept(result)
      this.flagRejectedLinks(result.document)
      return true
    } catch (error) {
      this.dirty = true
      this.failure = error.message
      if (error.status === 409) this.resolveConflict(error.data.lock_version)
      else if (!error.status) this.timer = setTimeout(() => this.save(), 5000)
      return false
    }
  }

  accept(result) {
    this.lockVersion = result.lock_version
    this.unpublished = result.unpublished
    this.isLive = result.live
    this.failure = null
  }

  async resolveConflict(current) {
    if (this.asking) return
    this.asking = true
    const mine = await confirmDialog("這份版型在別的視窗改過了。按「確定」用這個視窗的內容蓋過去，按「取消」載入那邊的內容。")
    this.asking = false
    if (!mine) { this.dirty = false; return location.reload() }

    this.lockVersion = current
    this.save()
  }

  // 網址不合法時伺服器會清空它，在欄位下面說明
  flagRejectedLinks(stored) {
    const found = this.selected && this.locate(this.selected)
    if (!found) return
    const twin = [ ...Object.values(stored.groups).flat(), ...stored.templates[this.template] ].find((section) => section.id === found.section.id)
    if (!twin) return

    const inspect = (fields, mine, theirs, root) => fields.filter((field) => field.type === "link" && mine[field.key] && !theirs?.[field.key]).forEach((field) => root?.querySelector(`[data-field="${field.key}"]`)?.rejected?.())
    const type = this.definition(found.section)
    inspect(type.fields, found.section.settings, twin.settings, this.panelTarget)
    found.section.blocks.forEach((block) => inspect(type.blocks.find((candidate) => candidate.key === block.type).fields, block.settings, twin.blocks.find((other) => other.id === block.id)?.settings, this.panelTarget.querySelector(`[data-block="${block.id}"]`)))
  }

  async publish() {
    if (!await this.save()) return
    if (!this.isLive && !await confirmDialog("要把商店換成這套版型嗎？顧客會馬上看到。")) return

    try {
      this.publishTarget.disabled = true
      this.accept(await request(this.urls.publish, { method: "POST", body: { lock_version: this.lockVersion, activate: true } }))
      this.published = true
    } catch (error) {
      this.failure = error.message
    }
    this.showStatus()
  }

  async discard() {
    if (!await confirmDialog("放棄上次發佈之後的所有修改？")) return
    clearTimeout(this.timer)
    if (this.saving) await this.saving
    this.dirty = false
    this.saving = null
    this.discardFormTarget.requestSubmit()
  }

  showStatus() {
    const busy = this.dirty || this.saving
    let text = "跟顧客看到的一樣"
    if (this.failure) text = this.failure
    else if (busy) text = "儲存中"
    else if (this.unpublished) text = "草稿已儲存，還沒發佈"
    else if (this.published) text = "已發佈，顧客看得到了"
    else if (!this.isLive) text = "草稿已儲存"
    if (this.unpublished && !busy) this.published = false

    this.statusTarget.textContent = text
    this.statusTarget.classList.toggle("danger-text", Boolean(this.failure))
    if (this.failure && !this.asking) this.statusTarget.append(" ", el("button", { type: "button", class: "link-button", onclick: () => { this.failure = null; this.save() } }, "重試"))
    this.liveTarget.replaceChildren(el("span", { class: `status status--${this.isLive ? "ok" : "off"}` }, this.isLive ? "使用中" : "沒有上線"))
    this.publishTarget.textContent = this.isLive ? "發佈" : "發佈並換上"
    this.publishTarget.disabled = this.isLive && !this.unpublished && !busy
    this.undoButton.disabled = this.past.length < 2
    this.redoButton.disabled = !this.future.length
  }

  showProblem(message) {
    this.problemTarget.textContent = message || ""
    this.problemTarget.hidden = !message
  }

  // ── 畫面 ──────────────────────────────────

  render() {
    this.tabTargets.forEach((button) => button.setAttribute("aria-pressed", button.dataset.tab === this.tab))
    this.element.dataset.panel = this.tab === "style" || this.selected ? "form" : "list"
    this.renderList()
    this.renderPanel()
    this.undoButton.disabled = this.past.length < 2
    this.redoButton.disabled = !this.future.length
  }

  renderList() {
    const name = this.schema.templates[this.template]
    const list = el("ul", { class: "section-list" }, this.sections.map((section) => this.sectionRow(section, true)))
    sortable(list, { item: ".section-row", handle: ".handle", onChange: () => {
      const order = [ ...list.children ].map((node) => node.dataset.id)
      this.sections.sort((a, b) => order.indexOf(a.id) - order.indexOf(b.id))
      this.changed()
    } })
    const full = this.sections.length >= this.schema.max_sections
    this.listTarget.replaceChildren(
      el("h2", { class: "editor__area" }, "頁首"), this.fixedList(this.doc.groups.header),
      el("h2", { class: "editor__area" }, name), list,
      el("button", { type: "button", class: "button button--plain button--small add-section", disabled: full, onclick: () => this.chooseSection() }, icon("plus"), full ? `一頁最多 ${this.schema.max_sections} 個區塊` : "加一個區塊"),
      el("h2", { class: "editor__area" }, "頁尾"), this.fixedList(this.doc.groups.footer))
  }

  fixedList(sections) { return el("ul", { class: "section-list" }, sections.map((section) => this.sectionRow(section, false))) }

  sectionRow(section, movable) {
    const label = this.definition(section).label
    const excerpt = shorten(this.excerpt(section))
    const toggle = iconButton(section.hidden ? "hidden" : "eye", section.hidden ? `顯示${label}` : `隱藏${label}`, () => { section.hidden = !section.hidden; this.changed(); this.renderList(); if (this.selected === section.id) this.renderPanel() })
    return el("li", { class: `section-row${section.id === this.selected ? " is-selected" : ""}${section.hidden ? " is-hidden" : ""}`, "data-id": section.id },
      movable ? el("span", { class: "handle", title: "拖曳換位置" }) : el("span", { class: "section-row__gap" }),
      el("button", { type: "button", class: "section-row__name", "aria-current": section.id === this.selected ? "true" : null, onclick: () => this.select(section.id) }, el("span", {}, label), excerpt && excerpt !== label ? el("small", {}, excerpt) : null),
      toggle)
  }

  excerpt(section) {
    const { heading, text, body } = section.settings
    return heading || plain(text) || plain(body)
  }

  renderPanel() {
    if (this.tab === "style") return this.renderTokens()

    const found = this.selected && this.locate(this.selected)
    if (!found) return this.panelTarget.replaceChildren(el("div", { class: "editor__hint" }, el("p", {}, "在左邊的清單或畫面上點一個區塊，就能改它的內容。"), el("p", { class: "muted" }, "修改會自動存成草稿，按下發佈之後顧客才看得到。")))

    const { section } = found
    const type = this.definition(section)
    const [ content, style ] = [ type.fields.filter((field) => !STYLE_KEYS.includes(field.key)), type.fields.filter((field) => STYLE_KEYS.includes(field.key)) ]
    this.panelTarget.replaceChildren(
      this.panelHead(type.label, found),
      ...(section.hidden ? [ el("p", { class: "notice" }, "這個區塊現在是隱藏的。") ] : []),
      ...this.fields(content, section.settings, section.id, () => this.refreshRow(section)),
      ...(type.blocks.length ? [ this.blockEditor(section, type) ] : []),
      ...(style.length ? [ el("h3", { class: "editor__group" }, "樣式"), ...this.fields(style, section.settings, section.id) ] : []),
      ...(content.length + style.length + type.blocks.length === 0 ? [ el("p", { class: "muted" }, "這個區塊沒有設定。") ] : []))
    this.panelTarget.scrollTop = 0
  }

  panelHead(title, found = null) {
    const tools = []
    if (found?.movable) {
      const { section, index, list } = found
      const type = this.definition(section)
      tools.push(
        iconButton("up", "往上移", () => this.move(found, -1), { disabled: index === 0 }), iconButton("down", "往下移", () => this.move(found, 1), { disabled: index === list.length - 1 }))
      if (!type.required) tools.push(iconButton("copy", "複製", () => this.duplicate(found), { disabled: this.countOf(type.key) >= type.limit || list.length >= this.schema.max_sections }), iconButton("trash", "刪除", () => this.remove(found)))
    }
    return el("div", { class: "editor__panel-head" }, el("button", { type: "button", class: "link-button editor__back", onclick: () => this.back() }, "← 回清單"), el("h2", {}, title), el("div", { class: "editor__tools" }, tools))
  }

  fields(fields, values, scope, after = () => {}) {
    return fields.map((field) => fieldNode(field, values[field.key], (value) => { values[field.key] = value; this.changed(`${scope}.${field.key}`); after() }, this.library))
  }

  refreshRow(section) {
    const row = this.listTarget.querySelector(`[data-id="${section.id}"]`)
    row?.replaceWith(this.sectionRow(section, this.locate(section.id).movable))
  }

  // ── 區塊操作 ──────────────────────────────

  countOf(key) { return this.sections.filter((section) => section.type === key).length }

  move({ section, list, index }, step) {
    list.splice(index, 1)
    list.splice(index + step, 0, section)
    this.changed()
    this.render()
    this.preview.mark(section.id)
  }

  duplicate({ section, list, index }) {
    const copy = structuredClone(section)
    copy.id = newId()
    copy.blocks.forEach((block) => { block.id = newId() })
    list.splice(index + 1, 0, copy)
    this.changed()
    this.select(copy.id)
  }

  remove({ section, list, index }) {
    list.splice(index, 1)
    this.selected = null
    this.changed()
    this.render()
    this.say(`已刪除「${this.definition(section).label}」`)
  }

  // 刪除後給一個馬上能按的復原
  say(message) {
    this.toast?.remove()
    this.toast = el("div", { class: "toast", role: "status" }, message, el("button", { type: "button", class: "link-button", onclick: () => { this.toast.remove(); this.undo() } }, "復原"))
    this.element.append(this.toast)
    clearTimeout(this.toastTimer)
    this.toastTimer = setTimeout(() => this.toast.remove(), 7000)
  }

  chooseSection() {
    const choices = Object.values(this.schema.sections).filter((type) => type.templates.includes(this.template) && !type.required)
    const close = () => { dialog.close(); dialog.remove() }
    const dialog = el("dialog", { class: "dialog--wide", "aria-labelledby": "choose-title" },
      el("div", { class: "dialog__head" }, el("h2", { id: "choose-title" }, "加一個區塊"), iconButton("close", "關閉", close)),
      el("div", { class: "dialog__body" }, el("ul", { class: "section-choices" }, choices.map((type) => {
        const used = this.countOf(type.key) >= type.limit
        return el("li", {}, el("button", { type: "button", disabled: used, onclick: () => { close(); this.insert(type) } }, sectionGlyph(type.key), el("strong", {}, type.label), el("small", {}, used ? `這一頁最多 ${type.limit} 個` : type.summary)))
      }))), el("div", { class: "dialog__foot" }, el("span", { class: "muted" }, this.selected ? "會加在目前選取的區塊下面。" : "會加在這一頁的最後面。")))
    dialog.addEventListener("close", () => dialog.remove())
    this.element.append(dialog)
    dialog.showModal()
  }

  insert(type) {
    const blocks = (type.starter.blocks || type.blocks.filter((block) => block.limit === 1).map((block) => ({ type: block.key }))).map((row) => this.newBlock(type, row.type, row.settings))
    const section = { id: newId(), type: type.key, hidden: false, settings: { ...this.defaults(type.fields), ...type.starter.settings }, blocks }
    const found = this.selected && this.locate(this.selected)
    this.sections.splice(found?.movable ? found.index + 1 : this.sections.length, 0, section)
    this.changed()
    this.select(section.id)
    this.save().then(() => setTimeout(() => this.preview.mark(section.id, { scroll: true }), 250))
  }

  defaults(fields) { return Object.fromEntries(fields.map((field) => [ field.key, field.default ?? null ])) }
  newBlock(type, key, settings = {}) { return { id: newId(), type: key, hidden: false, settings: { ...this.defaults(type.blocks.find((block) => block.key === key).fields), ...settings } } }

  // ── 區塊裡的小項目 ──────────────────────────

  blockEditor(section, type) {
    const list = el("ul", { class: "block-list" }, section.blocks.map((block) => this.blockRow(section, type, block)))
    const reorder = () => {
      const order = [ ...list.children ].map((node) => node.dataset.block)
      section.blocks.sort((a, b) => order.indexOf(a.id) - order.indexOf(b.id))
      this.changed()
    }
    sortable(list, { item: ".block-row", handle: ".handle", onChange: reorder })
    list.addEventListener("shift", reorder)
    const room = section.blocks.length < type.block_limit
    const adders = type.blocks.filter((block) => section.blocks.filter((row) => row.type === block.key).length < block.limit).map((block) =>
      el("button", { type: "button", class: "button button--plain button--small", disabled: !room, onclick: () => {
        const fresh = this.newBlock(type, block.key)
        section.blocks.push(fresh)
        this.openBlocks.add(fresh.id)
        this.changed()
        this.renderPanel()
        this.panelTarget.querySelector(`[data-block="${fresh.id}"]`)?.scrollIntoView({ block: "nearest" })
      } }, icon("plus"), type.blocks.length === 1 ? `加一個${block.label}` : block.label))
    return el("div", { class: "block-editor" }, el("h3", { class: "editor__group" }, type.blocks.length === 1 ? type.blocks[0].label : "內容順序"), list, el("div", { class: "actions" }, adders))
  }

  blockRow(section, type, block) {
    const kind = type.blocks.find((candidate) => candidate.key === block.type)
    const name = el("span", {})
    const describe = () => {
      const { question, title, heading, caption } = block.settings
      name.textContent = shorten(question || title || heading || caption || (block.settings.collection && this.library.collections[block.settings.collection]) || kind.label, 18)
    }
    describe()
    const row = el("li", { class: `block-row${block.hidden ? " is-hidden" : ""}`, "data-block": block.id })
    const nudge = (step) => { if (shift(row, step)) row.parentElement.dispatchEvent(new Event("shift")) }
    const tools = el("div", { class: "editor__tools" },
      iconButton("up", "往上移", () => nudge(-1)), iconButton("down", "往下移", () => nudge(1)),
      iconButton(block.hidden ? "hidden" : "eye", block.hidden ? "顯示" : "隱藏", () => { block.hidden = !block.hidden; this.changed(); this.renderPanel() }),
      iconButton("trash", "刪除", () => { section.blocks.splice(section.blocks.indexOf(block), 1); this.changed(); this.renderPanel(); this.say(`已刪除「${name.textContent}」`) }))
    if (!kind.fields.length) { row.append(el("div", { class: "block-row__head" }, el("span", { class: "handle" }), name, tools)); return row }

    const body = el("div", { class: "block-row__body" })
    const fill = () => { if (!body.children.length) body.append(...this.fields(kind.fields, block.settings, block.id, describe), tools) }
    const details = el("details", { open: this.openBlocks.has(block.id), ontoggle: () => { details.open ? (this.openBlocks.add(block.id), fill()) : this.openBlocks.delete(block.id) } }, el("summary", { class: "block-row__head" }, el("span", { class: "handle" }), name), body)
    if (details.open) fill()
    row.append(details)
    return row
  }

  // ── 整體樣式 ──────────────────────────────

  renderTokens() {
    const tokens = this.doc.tokens
    const warning = el("div", { class: "notice", hidden: true })
    const check = () => {
      const pairs = [ [ "文字和牆面", tokens.ink, tokens.wall ], [ "文字和淺色塊", tokens.ink, tokens.panel ], [ "按鈕文字和按鈕", tokens.button_ink, tokens.button ] ]
      const weak = pairs.filter(([ , front, back ]) => contrast(front, back) < 4.5)
      warning.hidden = !weak.length
      warning.replaceChildren(...weak.map(([ name, front, back ]) => el("p", {}, `${name}的對比只有 ${contrast(front, back).toFixed(1)}，低於 4.5 會有人看不清楚。`)))
    }
    check()
    const palettes = el("div", { class: "palettes" }, this.palettes.map((palette) => el("button", { type: "button", class: "palette", onclick: () => { Object.assign(tokens, palette.colors); this.changed(); this.renderPanel() } }, paletteSwatch(palette.colors), palette.name)))
    this.panelTarget.replaceChildren(this.panelHead("顏色與字型"),
      ...TOKEN_GROUPS.flatMap(([ title, keys ]) => [
        el("h3", { class: "editor__group" }, title), ...(title === "顏色" ? [ palettes ] : []),
        ...this.fields(this.schema.tokens.filter((field) => keys.includes(field.key)).sort((a, b) => keys.indexOf(a.key) - keys.indexOf(b.key)), tokens, "tokens", check),
        ...(title === "顏色" ? [ warning ] : [])
      ]))
    this.panelTarget.scrollTop = 0
  }
}

function paletteSwatch(colors) {
  const svg = document.createElementNS("http://www.w3.org/2000/svg", "svg")
  svg.setAttribute("viewBox", "0 0 48 16")
  svg.setAttribute("aria-hidden", "true")
  ;[ "wall", "ink", "accent", "button" ].forEach((key, index) => {
    const rect = document.createElementNS("http://www.w3.org/2000/svg", "rect")
    Object.entries({ x: index * 12, y: 0, width: 12, height: 16, fill: colors[key] }).forEach(([ name, value ]) => rect.setAttribute(name, value))
    svg.append(rect)
  })
  return svg
}
