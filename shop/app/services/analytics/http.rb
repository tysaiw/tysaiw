require "net/http"

module Analytics
  # 呼叫 Google 與 Meta。只連清單上的主機、驗證 TLS、不跟隨轉址、限制回應大小
  module Http
    HOSTS = %w[
      oauth2.googleapis.com analyticsdata.googleapis.com analyticsadmin.googleapis.com searchconsole.googleapis.com
      www.google-analytics.com graph.facebook.com
    ].freeze
    MAX_BODY = 8.megabytes

    Response = Data.define(:status, :body) do
      def ok? = status.between?(200, 299)
    end

    module_function

    def get(url, params: {}, headers: {})
      uri = URI.parse(url)
      uri.query = URI.encode_www_form(params) if params.any?
      request(Net::HTTP::Get.new(uri, headers))
    end

    def post_json(url, data, headers: {})
      message = Net::HTTP::Post.new(URI.parse(url), headers.merge("Content-Type" => "application/json"))
      message.body = data.to_json
      request(message)
    end

    def post_form(url, fields)
      message = Net::HTTP::Post.new(URI.parse(url), "Content-Type" => "application/x-www-form-urlencoded")
      message.body = URI.encode_www_form(fields)
      request(message)
    end

    def request(message)
      uri = message.uri
      raise ArgumentError, "不允許連線到 #{uri.host}" unless uri.is_a?(URI::HTTPS) && HOSTS.include?(uri.host)

      response = Net::HTTP.start(uri.host, uri.port, use_ssl: true, open_timeout: 8, read_timeout: 40, write_timeout: 15, max_retries: 1) do |http|
        http.request(message) { |incoming| read_limited(incoming) }
      end
      Response.new(response.code.to_i, parse(response.body))
    rescue Timeout::Error, SystemCallError, SocketError, IOError, OpenSSL::SSL::SSLError, Net::HTTPBadResponse, Net::ProtocolError
      raise Error.new("連不上 #{uri.host}，可能是對方暫時沒有回應，或主機擋住了對外連線", code: "network")
    end

    def read_limited(response)
      buffer = +""
      response.read_body do |chunk|
        buffer << chunk
        raise Error.new("對方回傳的資料太大", code: "too_large") if buffer.bytesize > MAX_BODY
      end
      response.body = buffer
    end

    def parse(body)
      data = JSON.parse(body.to_s.dup.force_encoding(Encoding::UTF_8).scrub("?"))
      data.is_a?(Hash) ? data : {}
    rescue JSON::ParserError
      {}
    end

    private_class_method :request, :read_limited, :parse
  end
end
