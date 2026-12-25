require "net/http"

module Gateways
  # 對外呼叫金流的 HTTP。驗證 TLS、不跟隨轉址、限制回應大小。
  # 逾時與斷線一律丟 OutcomeUnknown，由呼叫端決定要不要再查詢。
  module Http
    MAX_BODY = 1.megabyte
    # 一定要自己取名：藍新前面的防護看到預設的「Ruby」會直接回 403，查詢、退款、測試連線全部失敗
    USER_AGENT = "Shop/1.0"

    module_function

    def post_form(url, fields, read_timeout: 20)
      request(Net::HTTP::Post, url, URI.encode_www_form(fields), { "Content-Type" => "application/x-www-form-urlencoded" }, read_timeout)
    end

    def post_json(url, body, headers:, read_timeout: 20)
      request(Net::HTTP::Post, url, body, headers.merge("Content-Type" => "application/json"), read_timeout)
    end

    def get(url, headers: {}, read_timeout: 20)
      request(Net::HTTP::Get, url, nil, headers, read_timeout)
    end

    def request(verb, url, body, headers, read_timeout)
      uri = URI.parse(url)
      message = verb.new(uri, headers.merge("User-Agent" => USER_AGENT))
      message.body = body if body
      response = Outbound.start(uri, open_timeout: 8, read_timeout:, write_timeout: 10, max_retries: 0) do |http|
        http.request(message) { |incoming| read_limited(incoming) }
      end
      raise OutcomeUnknown, "HTTP #{response.code}" unless response.is_a?(Net::HTTPSuccess)

      response.body.to_s.dup.force_encoding(Encoding::UTF_8).scrub("?")
    rescue Net::OpenTimeout, Errno::ECONNREFUSED, SocketError, OpenSSL::SSL::SSLError, Net::ProtocolError => error
      # 連線根本沒建立，對方不可能處理到這個請求
      raise Rejected.new("無法連線到金流主機：#{error.message}", code: "connect")
    rescue Timeout::Error, SystemCallError, IOError, Net::HTTPBadResponse => error
      raise OutcomeUnknown, "#{error.class}: #{error.message}"
    end

    def read_limited(response)
      buffer = +""
      response.read_body do |chunk|
        buffer << chunk
        raise OutcomeUnknown, "回應內容過大" if buffer.bytesize > MAX_BODY
      end
      response.body = buffer
    end

    private_class_method :request, :read_limited
  end
end
