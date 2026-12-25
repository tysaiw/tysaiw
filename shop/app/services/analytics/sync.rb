module Analytics
  # 把 GA4、Search Console、Meta 的數據抓回來存。
  # 三個平台都會回頭修正前幾天的數字，所以每次都重抓整段期間蓋掉，不做增量。
  class Sync
    HISTORY = 181
    SPANS = [ 7, 28, 90 ].freeze

    def self.call(integration, today: Time.zone.today) = new(integration, today).call

    def initialize(integration, today)
      @integration = integration
      @config = integration.config
      @today = today
      @problems = Problems.new
      @steps = 0
    end

    def call
      return @problems unless @integration.ready?

      @integration.google? ? sync_google : sync_meta
      @integration.last_synced_at = Time.current if @steps > @problems.size
      @integration.update!(last_error: @problems.to_s.first(500).presence)
      @problems
    end

    private
      def history = (@today - HISTORY)..(@today - 1)
      def span(days) = (@today - days)..(@today - 1)

      def sync_google
        client = Google::Client.new(Google::Authorization.new(@integration))
        step("GA4") { sync_ga4(client, @config["ga4_property"]) } if @config["ga4_property"].present?
        step("Search Console") { sync_search(client, @config["search_site"]) } if @config["search_site"].present?
      end

      def sync_ga4(client, property)
        rows, about = client.traffic_by_day(property, history)
        MetricDay.store!("ga4", without_gaps(rows, Google::Client::GA4_METRICS.values, upto: @today - 1))
        SPANS.each { |days| MetricSnapshot.store!("ga4", "channels", days, client.channels(property, span(days))) }
        @integration.remember("ga4_time_zone" => about["timeZone"])
      end

      # Search Console 的資料晚兩三天才定案，還沒出來的日子就留空，不當成 0
      def sync_search(client, site)
        rows = client.search_by_day(site, history)
        MetricDay.store!("gsc", without_gaps(rows, %w[clicks impressions], upto: rows.keys.max))
        SPANS.each do |days|
          queries = client.search(site, span(days), "query", limit: 1000)
          MetricSnapshot.store!("gsc", "queries", days, queries.first(20))
          MetricSnapshot.store!("gsc", "openings", days, openings(queries))
          MetricSnapshot.store!("gsc", "pages", days, client.search(site, span(days), "page", limit: 15).map { |row| row.merge("name" => path_of(row["name"])) })
        end
      end

      # 排在第二頁前後、很多人看到卻很少人點的字，最值得花時間寫內容
      def openings(queries)
        queries.select { |row| row["position"].between?(6, 25) && row["impressions"] >= 20 }.sort_by { |row| -row["impressions"] }.first(12)
      end

      def sync_meta
        client = Meta::Client.new(@integration.credentials["access_token"])
        account = @config["ad_account"]
        step("Meta 廣告") do
          about = client.account(account)
          MetricDay.store!("meta", without_gaps(client.spend_by_day(account, history), %w[spend impressions clicks purchases purchase_value], upto: @today - 1))
          SPANS.each { |days| MetricSnapshot.store!("meta", "campaigns", days, client.campaigns(account, span(days))) }
          @integration.remember("currency" => about["currency"], "time_zone" => about["timezone_name"])
        end
      end

      # 平台不會回傳數字是 0 的日子，補上 0；第一筆資料之前的日子不補，那時候還沒開始記錄
      def without_gaps(rows, keys, upto:)
        return rows if rows.empty?

        zero = keys.index_with(0)
        (rows.keys.min..upto).to_h { |date| [ date, rows.fetch(date, zero) ] }
      end

      def path_of(url)
        URI.parse(url).path.presence || "/"
      rescue URI::InvalidURIError
        url
      end

      # GA4 失敗不影響 Search Console，各做各的
      def step(name, &)
        @steps += 1
        @problems.attempt(name, &)
      end
  end
end
