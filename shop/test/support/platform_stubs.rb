# 模擬 Google 與 Meta 的回應，格式照官方 API 描述檔
module PlatformStubs
  JSON_HEADERS = { "Content-Type" => "application/json" }.freeze
  CLIENT = { "client_id" => "123-abc.apps.googleusercontent.com", "client_secret" => "GOCSPX-abcdefghijkl" }.freeze
  META_TOKEN = "EAAB#{"x" * 60}".freeze

  def connect_google(property: "properties/123", site: "sc-domain:example.com")
    integration = Integration.for("google")
    integration.update!(credentials: CLIENT.merge("refresh_token" => "1//refresh"), config: { "ga4_property" => property, "search_site" => site }.compact)
    integration
  end

  def connect_meta(**config)
    integration = Integration.for("meta")
    integration.update!(credentials: { "access_token" => META_TOKEN }, config: { "ad_account" => "act_999" }.merge(config.stringify_keys))
    integration
  end

  def stub_google_token(status: 200, body: { access_token: "ya29.token", expires_in: 3599, token_type: "Bearer" })
    stub_request(:post, "https://oauth2.googleapis.com/token").to_return(json(body, status))
  end

  # days：{ 日期 => 造訪 }
  def stub_ga4(days: {}, channels: [ [ "Organic Search", 10, 1 ] ])
    stub_request(:post, "https://analyticsdata.googleapis.com/v1beta/properties/123:runReport").to_return do |request|
      body = JSON.parse(request.body)
      rows = if body["dimensions"].first["name"] == "date"
        days.map { |date, sessions| { dimensionValues: [ { value: date.strftime("%Y%m%d") } ], metricValues: [ sessions, sessions - 1, sessions * 3, 2, 1 ].map { |value| { value: value.to_s } } } }
      else
        channels.map { |name, *values| { dimensionValues: [ { value: name } ], metricValues: values.map { |value| { value: value.to_s } } } }
      end
      json(rows:, metadata: { timeZone: "Asia/Taipei", currencyCode: "TWD" })
    end
  end

  def stub_search_console(days: {}, queries: [])
    stub_request(:post, "https://searchconsole.googleapis.com/webmasters/v3/sites/sc-domain%3Aexample.com/searchAnalytics/query").to_return do |request|
      rows = case JSON.parse(request.body)["dimensions"].first
      when "date" then days.map { |date, clicks| { keys: [ date.iso8601 ], clicks: clicks.to_f, impressions: clicks * 20.0, ctr: 0.05, position: 8.25 } }
      when "query" then queries.map { |name, clicks, impressions, position| { keys: [ name ], clicks:, impressions:, ctr: 0.1, position: } }
      else [ { keys: [ "https://example.com/products/%E7%95%AB" ], clicks: 3, impressions: 40, ctr: 0.07, position: 5.0 } ]
      end
      json(rows:)
    end
  end

  def stub_meta_account(currency: "TWD")
    stub_request(:get, "https://graph.facebook.com/v27.0/act_999").with(query: hash_including("fields" => "name,currency,timezone_name"))
      .to_return(json(id: "act_999", name: "商店", currency:, timezone_name: "Asia/Taipei"))
  end

  def stub_meta_insights(days: {}, campaigns: [])
    stub_request(:get, "https://graph.facebook.com/v27.0/act_999/insights").with(query: hash_including({})).to_return do |request|
      rows = if request.uri.query_values["level"] == "account"
        days.map { |date, spend| insight(spend).merge(date_start: date.iso8601, date_stop: date.iso8601) }
      else
        campaigns.map { |name, spend| insight(spend).merge(campaign_name: name) }
      end
      json(data: rows)
    end
  end

  def json(body, status = 200) = { status:, body: body.to_json, headers: JSON_HEADERS }

  private
    def insight(spend)
      { spend: spend.to_s, impressions: "1000", inline_link_clicks: "20",
        actions: [ { action_type: "link_click", value: "20" }, { action_type: "purchase", value: "2" }, { action_type: "omni_purchase", value: "3" } ],
        action_values: [ { action_type: "omni_purchase", value: "4500.00" } ] }
    end
end
