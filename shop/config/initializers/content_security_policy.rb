# 前台與後台共用的內容安全政策。
# 沒有 unsafe-inline 也沒有 unsafe-eval，所以樣板裡不能寫 style="" 或 onclick=""。
# GA4 與 Meta 像素的網域只有在後台填了追蹤碼之後才會加入（見 TrackingPolicy）。
#
# LINE Pay 不在 form-action 清單：它用一般連結跳轉，不是表單送出。
payment_form_hosts = %w[
  https://payment.ecpay.com.tw https://payment-stage.ecpay.com.tw
  https://core.newebpay.com https://ccore.newebpay.com
]

Rails.application.configure do
  config.content_security_policy do |policy|
    policy.default_src :self
    policy.base_uri    :self
    policy.object_src  :none
    policy.script_src  :self
    policy.style_src   :self, "https://fonts.googleapis.com"
    policy.font_src    :self, "https://fonts.gstatic.com"
    policy.img_src     :self, :data, :blob
    policy.connect_src :self
    policy.frame_src   :self
    policy.frame_ancestors :self
    policy.manifest_src :self
    policy.worker_src  :none
    policy.form_action :self, *payment_form_hosts
    policy.upgrade_insecure_requests true if Rails.env.production?
  end

  config.content_security_policy_nonce_generator = ->(_request) { SecureRandom.base64(18) }
  config.content_security_policy_nonce_directives = %w[script-src style-src]
end
