# 前台只載入 Stimulus 與自己的模組；Turbo、Trix 與後台模組只有後台會載入
pin "@hotwired/stimulus", to: "stimulus.min.js", preload: %w[storefront admin theme_editor]
pin "@hotwired/turbo-rails", to: "turbo.min.js", preload: "admin"
pin "trix", to: "trix.js", preload: false

pin "storefront", preload: "storefront"
pin_all_from "app/javascript/storefront", under: "storefront", preload: "storefront"

pin "admin", preload: "admin"
pin "theme_editor", preload: "theme_editor"
pin_all_from "app/javascript/admin", under: "admin", preload: false
