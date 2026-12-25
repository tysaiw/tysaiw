require "net/http"

# 對外的 HTTPS 連線，金流與數據共用。一律驗證對方的憑證，不跟隨轉址。
module Outbound
  def self.start(uri, **options, &)
    raise ArgumentError, "只允許 HTTPS" unless uri.is_a?(URI::HTTPS)

    # 有些公司網路規定要經過代理伺服器對外。Net::HTTP 自己只看 http_proxy，不看 HTTPS_PROXY
    proxy = uri.find_proxy
    user, password = [ proxy&.user, proxy&.password ].map { |part| part && URI.decode_uri_component(part) }
    Net::HTTP.start(uri.host, uri.port, proxy&.hostname, proxy&.port, user, password, use_ssl: true, **options, &)
  end
end
