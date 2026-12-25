// 後台互動。頁面由伺服器產生，這裡只處理拖曳、圖庫、規格表這類需要即時反應的部分
import { Turbo } from "@hotwired/turbo-rails"
import { Application } from "@hotwired/stimulus"
import { confirmDialog } from "admin/dialogs"
import BulkController from "admin/bulk_controller"
import CopyController from "admin/copy_controller"
import CountController from "admin/count_controller"
import DirtyController from "admin/dirty_controller"
import ImageFieldController from "admin/image_field_controller"
import ImageListController from "admin/image_list_controller"
import KindController from "admin/kind_controller"
import LedgerController from "admin/ledger_controller"
import LibraryController from "admin/library_controller"
import MenuEditorController from "admin/menu_editor_controller"
import ProductListController from "admin/product_list_controller"
import RichTextController from "admin/rich_text_controller"
import ShotController from "admin/shot_controller"
import SwitchController from "admin/switch_controller"
import VariantsController from "admin/variants_controller"

Turbo.config.forms.confirm = confirmDialog

// 給 Trix 用：記住第一次載入頁面時的 nonce
window.initialNonce ||= document.querySelector("meta[name=csp-nonce]")?.content

const application = Application.start()
application.register("bulk", BulkController)
application.register("copy", CopyController)
application.register("count", CountController)
application.register("dirty", DirtyController)
application.register("image-field", ImageFieldController)
application.register("image-list", ImageListController)
application.register("kind", KindController)
application.register("ledger", LedgerController)
application.register("library", LibraryController)
application.register("menu-editor", MenuEditorController)
application.register("product-list", ProductListController)
application.register("rich-text", RichTextController)
application.register("shot", ShotController)
application.register("switch", SwitchController)
application.register("variants", VariantsController)

// 手機版的選單開關
document.addEventListener("click", (event) => {
  const toggle = event.target.closest("[data-nav-toggle]")
  if (!toggle) return

  const open = document.getElementById("side").classList.toggle("is-open")
  document.querySelectorAll("[data-nav-toggle]").forEach((button) => button.setAttribute("aria-expanded", open))
})

document.addEventListener("click", (event) => {
  if (!event.target.closest("[data-print]")) return

  event.preventDefault()
  window.print()
})
