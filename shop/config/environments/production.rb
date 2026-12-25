require "active_support/core_ext/integer/time"

Rails.application.configure do
  config.enable_reloading = false
  config.eager_load = true
  config.consider_all_requests_local = false
  config.action_controller.perform_caching = true
  config.public_file_server.headers = { "cache-control" => "public, max-age=#{1.year.to_i}, immutable" }

  config.active_storage.service = ENV.fetch("ACTIVE_STORAGE_SERVICE", "local").to_sym

  # TLS 由前面的反向代理處理，應用程式只接受 HTTPS 並送出 HSTS
  config.assume_ssl = true
  config.force_ssl = true
  config.ssl_options = {
    hsts: { expires: 1.year, subdomains: false, preload: false },
    redirect: { exclude: ->(request) { request.path == "/up" } }
  }

  config.log_tags = [ :request_id ]
  config.logger = ActiveSupport::TaggedLogging.logger(STDOUT)
  config.log_level = ENV.fetch("RAILS_LOG_LEVEL", "info")
  config.silence_healthcheck_path = "/up"
  config.active_support.report_deprecations = false

  config.cache_store = :solid_cache_store
  config.active_job.queue_adapter = :solid_queue

  config.i18n.fallbacks = true
  config.active_record.dump_schema_after_migration = false
  config.active_record.attributes_for_inspect = [ :id ]

  # 只回應自己的網域，擋掉偽造的 Host 標頭
  app_host = ENV.fetch("APP_HOST") { ENV["SECRET_KEY_BASE_DUMMY"] ? "localhost" : raise("請設定 APP_HOST，例如 shop.example.com") }
  config.hosts = [ app_host, *ENV.fetch("APP_HOST_ALIASES", "").split(",").map(&:strip).reject(&:empty?) ]
  config.host_authorization = { exclude: ->(request) { request.path == "/up" } }
  config.action_mailer.default_url_options = { host: app_host, protocol: "https" }
  config.action_controller.default_url_options = { host: app_host, protocol: "https" }

  # 前面還有 Cloudflare 之類的代理時，填它的 IP 範圍，速率限制才會認到真正的訪客
  if ENV["TRUSTED_PROXIES"].present?
    require "ipaddr"
    config.action_dispatch.trusted_proxies =
      ActionDispatch::RemoteIp::TRUSTED_PROXIES + ENV["TRUSTED_PROXIES"].split(",").map { |cidr| IPAddr.new(cidr.strip) }
  end

  config.action_mailer.perform_caching = false
  config.action_mailer.raise_delivery_errors = true
  if ENV["SMTP_ADDRESS"].present?
    config.action_mailer.delivery_method = :smtp
    config.action_mailer.smtp_settings = {
      address: ENV["SMTP_ADDRESS"],
      port: ENV.fetch("SMTP_PORT", 587).to_i,
      user_name: ENV["SMTP_USERNAME"],
      password: ENV["SMTP_PASSWORD"],
      authentication: :plain,
      enable_starttls: true,
      open_timeout: 10,
      read_timeout: 20
    }
  else
    config.action_mailer.perform_deliveries = false
  end
end
