require "test_helper"

module Analytics
  class ReportTest < ActiveSupport::TestCase
    setup do
      @today = Date.new(2026, 12, 20)
      @product = create_product(title: "提袋", price: 1000, stock: 50)
    end

    test "營收以付款時間計算、扣掉退款，不含測試訂單與今天" do
      sell(1000, on: "2026-12-19", attribution: { "utm_source" => "ig", "utm_medium" => "paid_social" })
      sell(1000, on: "2026-12-13 00:10", refunded: 400, attribution: { "referrer" => "www.google.com.tw" })
      sell(1000, on: "2026-12-12 23:50")
      sell(1000, on: "2026-12-20 09:00")
      sell(1000, on: "2026-12-18", test: true)

      report = Report.new(days: 7, today: @today)
      assert_equal Date.new(2026, 12, 13)..Date.new(2026, 12, 19), report.range
      assert_equal 1600 + 200, report.total(report.revenue)
      assert_equal 2, report.total(report.orders)
      assert_equal [ [ "Meta 廣告", 1, 1100 ], [ "搜尋引擎", 1, 700 ] ], report.order_sources
      assert_equal 1, report.orders_from_meta
      assert_equal [ [ @product.id, "提袋", 2, 2000 ] ], report.products
    end

    test "搜尋資料晚幾天到，比較時用每天平均，不會看起來變少" do
      rows = (Date.new(2026, 12, 6)..Date.new(2026, 12, 17)).map { |date| [ date, { "clicks" => 10, "impressions" => 100 } ] }
      MetricDay.store!("gsc", rows)
      report = Report.new(days: 7, today: @today)
      assert_equal 50, report.total(report.clicks)
      assert_equal 0, report.change(report.clicks)
      assert_equal Date.new(2026, 12, 17), report.clicks.last_day(report.range)
      assert_nil report.clicks.daily(report.range).last
    end

    test "沒有連接平台時不會用 0 假裝有資料" do
      report = Report.new(days: 28, today: @today)
      assert_nil report.total(report.sessions)
      assert_nil report.conversion_rate
      assert_nil report.revenue_per_spend
      assert_nil report.funnel
    end

    test "廣告帳號不是台幣就不算投報比" do
      MetricDay.store!("meta", [ [ Date.new(2026, 12, 19), { "spend" => 100 } ] ])
      sell(1000, on: "2026-12-19")
      assert_in_delta 11.0, Report.new(days: 7, today: @today).revenue_per_spend
      Integration.for("meta").update!(config: { "currency" => "USD" })
      assert_nil Report.new(days: 7, today: @today).revenue_per_spend
    end

    test "分辨訂單來源" do
      {
        { "gclid" => "x" } => "Google 廣告", { "utm_source" => "facebook", "utm_medium" => "cpc" } => "Meta 廣告", { "utm_source" => "instagram", "utm_medium" => "bio" } => "Facebook、Instagram",
        { "fbclid" => "x", "referrer" => "l.facebook.com" } => "Facebook、Instagram", { "utm_source" => "line", "utm_medium" => "oa" } => "LINE", { "referrer" => "duckduckgo.com" } => "搜尋引擎",
        { "referrer" => "www.popdaily.com.tw" } => "popdaily.com.tw", { "utm_source" => "newsletter", "utm_medium" => "email" } => "電子報與信件", {} => "直接輸入網址或不明"
      }.each { |attribution, expected| assert_equal expected, OrderSource.label(attribution), attribution.inspect }
      assert_equal "詢價成交", OrderSource.label({ "gclid" => "x" }, quote: true)
    end

    private
      def sell(_price, on:, refunded: 0, test: false, attribution: {})
        order = place_order(@product.variants.first)
        order.update!(payment_status: refunded.positive? ? "partially_refunded" : "paid", paid_at: Time.zone.parse(on), refunded_total: refunded, test:, attribution:)
      end
  end
end
