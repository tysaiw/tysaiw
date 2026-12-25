// 版型編輯器的入口。只有編輯器這一頁會載入
import { Application } from "@hotwired/stimulus"
import RichTextController from "admin/rich_text_controller"
import ThemeEditorController from "admin/theme_editor_controller"

window.initialNonce ||= document.querySelector("meta[name=csp-nonce]")?.content

const application = Application.start()
application.register("rich-text", RichTextController)
application.register("theme-editor", ThemeEditorController)
