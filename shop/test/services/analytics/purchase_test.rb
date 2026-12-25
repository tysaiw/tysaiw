require "test_helper"

module Analytics
  class PurchaseTest < ActiveSupport::TestCase
    PIXEL = "123456789012345"

    setup do
      StoreSetting.current.update!(meta_pixel_id: PIXEL, ga4_measurement_id: "G-ABC123DEF4")
      @order = place_order(create_product(title: "帆布提袋", price: 680).variants.first, quantity: 2)
      @order.update!(client_ip: "203.0.113.9", user_agent: "Mozilla/5.0", test: false,
        attribution: { "fbclid" => "IwAR123", "at" => 1_780_000_000, "fbp" => "fb.1.1.2", "ga_client_id" => "111.222", "ga_session_id" => "1780000000" })
    end

    test "回傳給 Meta 的個資都先雜湊，編號和瀏覽器送的一致" do
      connect_meta(send_purchases: true)
      sent = nil
      stub_request(:post, "https://graph.facebook.com/v27.0/#{PIXEL}/events").to_return { |request| sent = JSON.parse(request.body); json(events_received: 1) }
      pay(@order)
      PurchaseEventJob.perform_now(@order.id, "meta")

      event = sent["data"].first
      user = event["user_data"]
      assert_equal [ "Purchase", "website", "purchase-#{@order.number}" ], event.values_at("event_name", "action_source", "event_id")
      assert_equal Purchase.new(@order).for_browser[:event_id], event["event_id"]
      assert_equal [ sha("buyer@example.com") ], user["em"]
      assert_equal [ sha("886912345678") ], user["ph"]
      assert_equal sha("tw"), user["country"]
      assert_equal "fb.1.1780000000000.IwAR123", user["fbc"]
      assert_equal @order.total, event.dig("custom_data", "value")
      assert_equal 2, event.dig("custom_data", "num_items")
      raw = sent.to_json
      [ @order.email, "0912345678", "912345678", @order.customer_name ].each { |secret| assert_not_includes raw, secret }
      assert_equal true, Integration.for("meta").config.dig("last_purchase", "ok")
    end

    test "沒有勾選回傳、測試訂單、還沒付款，都不送" do
      connect_meta
      pay(@order)
      PurchaseEventJob.perform_now(@order.id, "meta")

      Integration.for("meta").remember("send_purchases" => true)
      @order.update!(test: true)
      PurchaseEventJob.perform_now(@order.id, "meta")
      @order.update!(test: false, payment_status: "pending")
      PurchaseEventJob.perform_now(@order.id, "meta")
      assert_not_requested :post, /graph.facebook.com/
    end

    test "Meta 忙線時重試，設定錯誤就記下原因不重試" do
      connect_meta(send_purchases: true)
      pay(@order)
      stub_request(:post, /graph.facebook.com/).to_return(json({ error: { code: 2, message: "Service temporarily unavailable" } }, 500))
      assert_enqueued_with(job: PurchaseEventJob) { PurchaseEventJob.perform_now(@order.id, "meta") }

      stub_request(:post, /graph.facebook.com/).to_return(json({ error: { code: 190, message: "Error validating access token" } }, 401))
      assert_no_enqueued_jobs { PurchaseEventJob.perform_now(@order.id, "meta") }
      result = Integration.for("meta").config["last_purchase"]
      assert_equal false, result["ok"]
      assert_match(/權杖失效/, result["message"])
    end

    test "GA4 只補送離開網站之後才付的訂單" do
      integration = connect_google
      integration.update!(credentials: integration.credentials.merge("measurement_secret" => "abcdefghij_KLMN"))
      sent = []
      stub_request(:post, /www.google-analytics.com\/mp\/collect/).to_return { |request| sent << [ request.uri.query_values, JSON.parse(request.body) ]; { status: 204 } }

      pay(@order)
      PurchaseEventJob.perform_now(@order.id, "google")
      assert_empty sent, "刷卡的客人會回到訂單頁，由瀏覽器送"

      atm = place_order(create_product(title: "明信片").variants.first, payment_choice: "ecpay:atm")
      atm.update!(attribution: @order.attribution, test: false)
      pay(atm, choice: "ecpay:atm")
      PurchaseEventJob.perform_now(atm.id, "google")
      query, body = sent.first
      assert_equal "G-ABC123DEF4", query["measurement_id"]
      assert_equal "111.222", body["client_id"]
      assert_equal [ "purchase", atm.number, "1780000000" ], [ body["events"][0]["name"], *body["events"][0]["params"].values_at("transaction_id", "session_id") ]
    end

    test "付款成功會排入回傳工作，兩個平台分開" do
      assert_enqueued_jobs(2, only: PurchaseEventJob) { PurchaseEventJob.perform_now(@order.tap { |order| pay(order) }.id) }
    end

    private
      def sha(value) = Digest::SHA256.hexdigest(value)

      def pay(order, choice: "ecpay:credit")
        payment, = start_payment(order, choice:)
        payment.update!(status: "paid", paid_at: Time.current)
        order.update!(payment_status: "paid", paid_at: Time.current)
      end
  end
end
