module Analytics
  module Google
    # GA4 Data API、GA4 Admin API 與 Search Console API，全部唯讀
    class Client
      DATA = "https://analyticsdata.googleapis.com/v1beta"
      ADMIN = "https://analyticsadmin.googleapis.com/v1beta"
      SEARCH = "https://searchconsole.googleapis.com/webmasters/v3"
      API_NAMES = {
        "analyticsdata.googleapis.com" => "Google Analytics Data API", "analyticsadmin.googleapis.com" => "Google Analytics Admin API",
        "searchconsole.googleapis.com" => "Google Search Console API"
      }.freeze
      GA4_METRICS = { "sessions" => "sessions", "totalUsers" => "users", "screenPageViews" => "page_views", "addToCarts" => "add_to_carts", "checkouts" => "checkouts" }.freeze
      MAX_PAGES = 10

      def initialize(authorization)
        @authorization = authorization
      end

      # [["properties/123", "商店（帳戶名稱）"], …]
      def properties
        list = []
        token = nil
        MAX_PAGES.times do
          data = get("#{ADMIN}/accountSummaries", { pageSize: 200, pageToken: token }.compact)
          Array(data["accountSummaries"]).each do |account|
            Array(account["propertySummaries"]).each { |property| list << [ property["property"], "#{property["displayName"]}（#{account["displayName"]}）" ] }
          end
          break if (token = data["nextPageToken"].presence).nil?
        end
        list
      end

      # 資源底下網站的評估 ID，例如 G-ABC123。店主不用自己找
      def measurement_ids(property)
        Array(get("#{ADMIN}/#{property}/dataStreams", { pageSize: 50 })["dataStreams"]).filter_map { |stream| stream.dig("webStreamData", "measurementId") }
      end

      def sites
        Array(get("#{SEARCH}/sites")["siteEntry"]).reject { |site| site["permissionLevel"] == "siteUnverifiedUser" }.map { |site| site["siteUrl"] }
      end

      # { 日期 => { "sessions" => 12, … } }，以及資源的時區與幣別
      def traffic_by_day(property, range)
        data = report(property, range, dimension: "date", metrics: GA4_METRICS.keys, limit: 400)
        rows = data["rows"].to_h { |row| [ Date.strptime(row.dig("dimensionValues", 0, "value"), "%Y%m%d"), metrics_from(row, GA4_METRICS.values) ] }
        [ rows, data["metadata"].to_h.slice("timeZone", "currencyCode") ]
      end

      def channels(property, range)
        data = report(property, range, dimension: "sessionDefaultChannelGroup", metrics: %w[sessions ecommercePurchases], limit: 20, order: "sessions")
        data["rows"].map { |row| { "name" => row.dig("dimensionValues", 0, "value") }.merge(metrics_from(row, %w[sessions purchases])) }
      end

      def search_by_day(site, range)
        search(site, range, "date", limit: 1000).to_h { |row| [ Date.iso8601(row["name"]), row.except("name") ] }
      end

      def search(site, range, dimension, limit:)
        body = { startDate: range.begin.iso8601, endDate: range.end.iso8601, dimensions: [ dimension ], rowLimit: limit }
        data = post("#{SEARCH}/sites/#{ERB::Util.url_encode(site)}/searchAnalytics/query", body)
        Array(data["rows"]).map do |row|
          { "name" => row["keys"].first, "clicks" => row["clicks"].to_i, "impressions" => row["impressions"].to_i, "position" => row["position"].to_f.round(1) }
        end
      end

      private
        def report(property, range, dimension:, metrics:, limit:, order: nil)
          body = {
            dateRanges: [ { startDate: range.begin.iso8601, endDate: range.end.iso8601 } ], dimensions: [ { name: dimension } ],
            metrics: metrics.map { |name| { name: } }, limit: limit.to_s
          }
          body[:orderBys] = [ { metric: { metricName: order }, desc: true } ] if order
          data = post("#{DATA}/#{property}:runReport", body)
          data.merge("rows" => Array(data["rows"]))
        end

        def metrics_from(row, names) = names.zip(row["metricValues"].map { |cell| cell["value"].to_i }).to_h

        def get(url, params = {}) = check(Http.get(url, params:, headers:), url)
        def post(url, body) = check(Http.post_json(url, body, headers:), url)
        def headers = { "Authorization" => "Bearer #{@authorization.access_token}" }

        def check(response, url)
          return response.body if response.ok?

          raise Error.new(explain(response, API_NAMES.fetch(URI.parse(url).host)), code: response.status.in?([ 429, 500, 502, 503, 504 ]) ? "busy" : response.status.to_s)
        end

        def explain(response, api)
          error = response.body["error"].then { |value| value.is_a?(Hash) ? value : {} }
          reasons = Array(error["details"]).filter_map { |detail| detail["reason"] if detail.is_a?(Hash) } + Array(error["errors"]).filter_map { |item| item["reason"] if item.is_a?(Hash) }
          if reasons.intersect?(%w[SERVICE_DISABLED accessNotConfigured]) then "還沒有啟用「#{api}」。到 Google Cloud 的「API 和服務」→「程式庫」搜尋並啟用，等一兩分鐘再試"
          elsif reasons.intersect?(%w[ACCESS_TOKEN_SCOPE_INSUFFICIENT insufficientPermissions]) then "授權時沒有勾選這一項的權限。請重新連接，並在 Google 的畫面把兩個項目都勾起來"
          elsif response.status == 401 then "Google 沒有接受授權，請重新連接"
          elsif response.status == 403 then "你授權的 Google 帳號沒有權限讀取這份資料（#{api}）"
          elsif response.status == 404 then "Google 找不到選取的資源，可能已經刪除。請重新選擇"
          elsif response.status == 429 then "Google 的用量到上限了，過一陣子會自動再試"
          elsif response.status >= 500 then "Google 暫時沒有回應，過一陣子會自動再試"
          else "#{api} 沒有接受請求：#{error["message"].to_s.first(200)}"
          end
        end
    end
  end
end
