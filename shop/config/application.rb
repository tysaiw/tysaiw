require_relative "boot"

require "rails"
require "active_model/railtie"
require "active_job/railtie"
require "active_record/railtie"
require "active_storage/engine"
require "action_controller/railtie"
require "action_mailer/railtie"
require "action_view/railtie"
require "rails/test_unit/railtie"

Bundler.require(*Rails.groups)

module Shop
  class Application < Rails::Application
    config.load_defaults 8.1
    config.autoload_lib(ignore: %w[assets tasks])

    config.time_zone = "Asia/Taipei"
    config.i18n.default_locale = :"zh-TW"
    config.i18n.available_locales = [ :"zh-TW", :en ]
    config.active_model.i18n_customize_full_message = true

    # 內建的 Active Storage 網址會讓人直接抓到原始大圖。
    # 關掉預設路由，圖片一律經過 MediaController，只給固定尺寸的縮圖。
    config.active_storage.draw_routes = false
    config.active_storage.variant_processor = :vips

    config.generators.system_tests = nil

    # 不對外透露每次處理花了多久
    config.middleware.delete Rack::Runtime

    # 出錯的欄位由各自的表單標示，不要讓 Rails 另外包一層 div
    config.action_view.field_error_proc = ->(html, _instance) { html }

    # 正式環境的後台帳號一律要開兩步驟驗證
    config.x.require_two_factor = Rails.env.production?
  end
end
