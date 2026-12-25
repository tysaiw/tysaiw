# 後台填了 GA4 或 Meta 像素編號，才會載入對應的程式並放寬安全政策。
# 報價頁不載入任何第三方追蹤；訂單頁只在剛付完款時載入一次，用來記錄購買。
module TrackingPolicy
  extend ActiveSupport::Concern

  included do
    helper_method :tracking_config

    content_security_policy do |policy|
      next if tracking_config.nil?

      if tracking_config[:ga4]
        extend_policy(policy, "script-src", "https://www.googletagmanager.com")
        extend_policy(policy, "connect-src", "https://*.google-analytics.com", "https://*.analytics.google.com", "https://*.googletagmanager.com")
        extend_policy(policy, "img-src", "https://*.google-analytics.com", "https://*.googletagmanager.com")
      end
      if tracking_config[:pixel]
        extend_policy(policy, "script-src", "https://connect.facebook.net")
        extend_policy(policy, "connect-src", "https://www.facebook.com", "https://connect.facebook.net")
        extend_policy(policy, "img-src", "https://www.facebook.com")
      end
    end
  end

  class_methods do
    def without_tracking(**options) = before_action(-> { @tracking_disabled = true }, prepend: true, **options)
  end

  private
    def tracking_config
      return if @tracking_disabled || preview? || staff?

      settings = StoreSetting.current
      { ga4: settings.ga4_measurement_id.presence, pixel: settings.meta_pixel_id.presence }.compact.presence
    end

    def extend_policy(policy, directive, *sources)
      policy.directives[directive] = (policy.directives[directive] || [ "'self'" ]) + sources
    end
end
