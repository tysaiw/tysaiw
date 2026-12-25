module Analytics
  # 連接之後，把帳號底下有的資源列出來讓店主用選的，不用自己去找編號。
  # 只有一個可選、或網址剛好對得上時就直接選好。
  class Discover
    attr_reader :problems

    def initialize(integration, host: nil)
      @integration = integration
      @host = host
      @problems = Problems.new
    end

    def call
      @integration.google? ? google : meta
      @integration.update!(last_error: @problems.to_s.first(500).presence)
      fill_tracking_ids
      self
    end

    # 選好資源之後，追蹤碼也順手填上。已經填過的不動
    def fill_tracking_ids
      @integration.google? ? fill_measurement_id : fill_pixel
    end

    def summary
      names = @integration.google? ? { "properties" => "個 GA4 資源", "sites" => "個 Search Console 網站" } : { "accounts" => "個廣告帳號", "pixels" => "個像素" }
      names.filter_map { |key, unit| "#{@integration.options(key).size} #{unit}" if @integration.options(key).any? }.join("、")
    end

    private
      def config = @integration.config

      def google
        properties = attempt("GA4") { google_client.properties }
        sites = attempt("Search Console") { google_client.sites.map { |site| [ site, site.delete_prefix("sc-domain:") ] } }
        choose("properties" => properties, "sites" => sites)
        pick("ga4_property", properties)
        pick("search_site", sites, sites&.find { |site, _| ours?(site) })
      end

      def meta
        accounts = attempt("廣告帳號") { meta_client.ad_accounts }
        choose("accounts" => accounts)
        pick("ad_account", accounts)
      end

      # 讀不到清單時保留上次的，不要因為一次斷線就把選單清空
      def choose(lists)
        @integration.config = config.merge("options" => config["options"].to_h.merge(lists.compact))
      end

      def pick(key, list, preferred = nil)
        return if config[key].present? || list.blank?

        chosen = preferred || (list.first if list.one?)
        @integration.config = config.merge(key => chosen.first) if chosen
      end

      def ours?(site)
        return false if @host.blank?

        domain = site[/\Asc-domain:(.+)\z/, 1]
        domain ? (@host == domain || @host.end_with?(".#{domain}")) : URI.parse(site).host == @host
      rescue URI::InvalidURIError
        false
      end

      def fill_measurement_id
        return if config["ga4_property"].blank?

        ids = attempt("GA4 評估 ID") { google_client.measurement_ids(config["ga4_property"]) } || []
        @integration.remember("options" => config["options"].to_h.merge("measurement_ids" => ids.map { |id| [ id, id ] }))
        settings = StoreSetting.current
        settings.update(ga4_measurement_id: ids.first) if settings.ga4_measurement_id.blank? && ids.one?
      end

      def fill_pixel
        return if config["ad_account"].blank?

        pixels = attempt("像素") { meta_client.pixels(config["ad_account"]) } || []
        @integration.remember("options" => config["options"].to_h.merge("pixels" => pixels))
        settings = StoreSetting.current
        settings.update(meta_pixel_id: pixels.first.first) if settings.meta_pixel_id.blank? && pixels.one?
      end

      def google_client = @google_client ||= Google::Client.new(Google::Authorization.new(@integration))
      def meta_client = @meta_client ||= Meta::Client.new(@integration.credentials["access_token"])

      def attempt(name, &) = @problems.attempt(name, &)
  end
end
