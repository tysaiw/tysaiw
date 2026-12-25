require "test_helper"

module Analytics
  class SyncTest < ActiveSupport::TestCase
    setup { @today = Date.new(2026, 12, 20) }

    test "Google：每日數據補上空白的日子，還沒定案的搜尋資料留空" do
      integration = connect_google
      stub_google_token
      stub_ga4(days: { Date.new(2026, 12, 10) => 40, Date.new(2026, 12, 12) => 55 })
      stub_search_console(days: { Date.new(2026, 12, 11) => 7, Date.new(2026, 12, 16) => 9 },
        queries: [ [ "油畫", 12, 300, 3.0 ], [ "掛畫 尺寸", 1, 900, 14.2 ], [ "少見字", 0, 5, 12.0 ] ])

      assert Sync.call(integration, today: @today).none?

      ga4 = MetricDay.where(source: "ga4").order(:date).pluck(:date, :data).to_h
      assert_equal Date.new(2026, 12, 10)..Date.new(2026, 12, 19), ga4.keys.first..ga4.keys.last
      assert_equal({ "sessions" => 40, "users" => 39, "page_views" => 120, "add_to_carts" => 2, "checkouts" => 1 }, ga4[Date.new(2026, 12, 10)])
      assert_equal 0, ga4[Date.new(2026, 12, 11)]["sessions"]

      assert_equal Date.new(2026, 12, 16), MetricDay.where(source: "gsc").maximum(:date), "還沒出來的日子不能存成 0"
      assert_equal %w[油畫 掛畫\ 尺寸 少見字], MetricSnapshot.rows("gsc", "queries", 28).pluck("name")
      assert_equal [ "掛畫 尺寸" ], MetricSnapshot.rows("gsc", "openings", 28).pluck("name")
      assert_equal "/products/%E7%95%AB", MetricSnapshot.rows("gsc", "pages", 7).first["name"]
      assert_equal [ { "name" => "Organic Search", "sessions" => 10, "purchases" => 1 } ], MetricSnapshot.rows("ga4", "channels", 90)

      integration.reload
      assert_nil integration.last_error
      assert_equal :working, integration.state
      assert integration.last_synced_at
    end

    test "GA4 沒開 API 時說清楚要去哪裡開，Search Console 照樣更新" do
      integration = connect_google
      stub_google_token
      stub_request(:post, /analyticsdata/).to_return(json({ error: { code: 403, status: "PERMISSION_DENIED", message: "Google Analytics Data API has not been used in project 1 before or it is disabled.",
        details: [ { "@type" => "type.googleapis.com/google.rpc.ErrorInfo", reason: "SERVICE_DISABLED" } ] } }, 403))
      stub_search_console(days: { Date.new(2026, 12, 11) => 7 })

      problems = Sync.call(integration, today: @today)
      assert_match(/GA4：還沒有啟用「Google Analytics Data API」/, problems.to_s)
      assert_not problems.temporary?
      assert MetricDay.where(source: "gsc").exists?
      assert_equal :failing, integration.reload.state
      assert integration.last_synced_at, "有一邊成功就算有更新"
    end

    test "授權失效時兩邊只講一次" do
      integration = connect_google
      stub_google_token(status: 400, body: { error: "invalid_grant", error_description: "Token has been expired or revoked." })
      message = Sync.call(integration, today: @today).to_s
      assert_match(/\AGA4、Search Console：Google 的授權已經失效/, message)
      assert_equal 1, message.scan("授權已經失效").size
      assert_nil integration.reload.last_synced_at
    end

    test "Google 忙線時稍後自動再試，最多三次" do
      connect_google(site: nil)
      stub_google_token
      stub_request(:post, /analyticsdata/).to_return(status: 503, body: "{}")
      assert_enqueued_with(job: SyncJob, args: [ "google", 2 ]) { SyncJob.perform_now("google") }
      assert_no_enqueued_jobs { SyncJob.perform_now("google", 3) }
    end

    test "Meta：用廣告管理員的購買算法，錯誤訊息不外洩權杖" do
      integration = connect_meta
      stub_meta_account
      stub_meta_insights(days: { Date.new(2026, 12, 18) => "812.40" }, campaigns: [ [ "小活動", 100 ], [ "大活動", 900 ] ])
      assert Sync.call(integration, today: @today).none?
      assert_equal({ "spend" => 812, "impressions" => 1000, "clicks" => 20, "purchases" => 3, "purchase_value" => 4500 }, MetricDay.find_by(source: "meta", date: "2026-12-18").data)
      assert_equal 0, MetricDay.find_by(source: "meta", date: "2026-12-19").data["spend"]
      assert_equal %w[大活動 小活動], MetricSnapshot.rows("meta", "campaigns", 7).pluck("name")
      assert_equal "TWD", integration.reload.config["currency"]

      stub_request(:get, /graph.facebook.com/).to_return(json({ error: { message: "Malformed access token #{PlatformStubs::META_TOKEN}", type: "OAuthException", code: 2500 } }, 400))
      message = Sync.call(integration, today: @today).to_s
      assert_match(/Meta 沒有接受請求/, message)
      assert_not_includes message, PlatformStubs::META_TOKEN
      assert_not_includes integration.reload.last_error, "EAAB"
    end

    test "換了資源，舊資源的數據就清掉" do
      integration = connect_google
      MetricDay.store!("ga4", [ [ Date.yesterday, { sessions: 9 } ] ])
      MetricDay.store!("gsc", [ [ Date.yesterday, { clicks: 3 } ] ])
      integration.update!(config: integration.config.merge("ga4_property" => "properties/456"))
      assert_not MetricDay.where(source: "ga4").exists?
      assert MetricDay.where(source: "gsc").exists?
    end

    test "只連清單上的主機" do
      assert_raises(ArgumentError) { Http.get("https://evil.example.com/") }
      assert_raises(ArgumentError) { Http.get("http://graph.facebook.com/") }
    end
  end
end
