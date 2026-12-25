// 前台互動。所有功能沒有 JavaScript 也能用，這裡只是讓它更順手
import { Application } from "@hotwired/stimulus"
import AutosubmitController from "storefront/autosubmit_controller"
import CheckoutController from "storefront/checkout_controller"
import CopyController from "storefront/copy_controller"
import HandoffController from "storefront/handoff_controller"
import PollController from "storefront/poll_controller"
import VariantsController from "storefront/variants_controller"
import WallController from "storefront/wall_controller"
import "storefront/cart"
import "storefront/menu"
import "storefront/tracking"

const application = Application.start()
application.register("autosubmit", AutosubmitController)
application.register("checkout", CheckoutController)
application.register("copy", CopyController)
application.register("handoff", HandoffController)
application.register("poll", PollController)
application.register("variants", VariantsController)
application.register("wall", WallController)

document.querySelector("[data-form-errors]")?.focus()
