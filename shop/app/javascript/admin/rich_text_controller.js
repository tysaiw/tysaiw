import { Controller } from "@hotwired/stimulus"
import { pickMedia } from "admin/media_picker"

// 文字編輯器（Trix）。只在有編輯器的頁面才下載，工具列換成中文並加上大小標與圖庫
const TOOLBAR = `
  <div class="rich-tools" role="toolbar" aria-label="文字格式">
    <button type="button" data-trix-attribute="heading2" title="大標">大標</button>
    <button type="button" data-trix-attribute="heading3" title="小標">小標</button>
    <span class="rich-tools__gap"></span>
    <button type="button" data-trix-attribute="bold" data-trix-key="b" title="粗體"><strong>粗</strong></button>
    <button type="button" data-trix-attribute="italic" data-trix-key="i" title="斜體"><em>斜</em></button>
    <button type="button" data-trix-attribute="href" data-trix-action="link" data-trix-key="k" title="連結">連結</button>
    <span class="rich-tools__gap"></span>
    <button type="button" data-trix-attribute="bullet" title="項目清單">清單</button>
    <button type="button" data-trix-attribute="number" title="編號清單">編號</button>
    <button type="button" data-trix-attribute="quote" title="引用">引用</button>
    <button type="button" data-trix-action="x-image" title="插入圖片">圖片</button>
    <span class="rich-tools__gap"></span>
    <button type="button" data-trix-action="undo" data-trix-key="z" title="復原">復原</button>
    <button type="button" data-trix-action="redo" data-trix-key="shift+z" title="重做">重做</button>
    <div data-trix-dialogs>
      <div class="rich-tools__link" data-trix-dialog="href" data-trix-dialog-attribute="href">
        <input type="text" name="href" placeholder="https:// 或 /pages/…" aria-label="連結網址" data-trix-input disabled>
        <button type="button" data-trix-method="setAttribute">套用</button>
        <button type="button" data-trix-method="removeAttribute">移除</button>
      </div>
    </div>
  </div>`

let loading

export function loadTrix() {
  return loading ||= (async () => {
    // Turbo 換頁後 csp-nonce 會變，但瀏覽器認的仍是第一次載入時的那一個
    if (!document.querySelector("meta[name=trix-csp-nonce]")) {
      const meta = document.createElement("meta")
      meta.name = "trix-csp-nonce"
      meta.content = window.initialNonce || ""
      document.head.append(meta)
    }
    const module = await import("trix")
    const Trix = module.default || window.Trix
    Object.assign(Trix.config.blockAttributes, {
      default: { tagName: "p", parse: false, breakOnReturn: true },
      heading2: { tagName: "h2", terminal: true, breakOnReturn: true, group: false },
      heading3: { tagName: "h3", terminal: true, breakOnReturn: true, group: false }
    })
    Object.assign(Trix.config.attachments.preview, { caption: { name: false, size: false } })
    Trix.config.lang.captionPlaceholder = "圖說（選填）"
    Trix.config.lang.remove = "移除"
    Trix.config.toolbar.getDefaultHTML = () => TOOLBAR
    return Trix
  })()
}

export default class extends Controller {
  static targets = [ "editor" ]

  async connect() {
    this.element.addEventListener("trix-file-accept", (event) => event.preventDefault())
    this.element.addEventListener("trix-action-invoke", (event) => { if (event.actionName === "x-image") this.insertImage() })
    this.element.addEventListener("trix-initialize", () => { this.original = this.editorTarget.value })
    this.element.addEventListener("trix-change", () => {
      if (this.original === undefined || this.editorTarget.value === this.original) return
      this.element.dispatchEvent(new Event("change", { bubbles: true }))
    })
    this.Trix = await loadTrix()
  }

  async insertImage() {
    const [ asset ] = await pickMedia({ title: "插入圖片" })
    if (!asset) return

    this.editorTarget.editor.insertAttachment(new this.Trix.Attachment({ url: asset.url, contentType: "image/webp", width: asset.width, height: asset.height }))
  }
}
