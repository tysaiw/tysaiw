require "test_helper"

module Admin
  class IntegrationsTest < ActionDispatch::IntegrationTest
    test "連接 Google：帶著 state 與 PKCE 過去，回來換到授權並自動選好資源" do
      sign_in
      patch admin_integration_path("google"), params: { credentials: PlatformStubs::CLIENT }
      assert_redirected_to edit_admin_integration_path("google")

      get admin_google_connect_path
      location = URI.parse(response.location)
      query = Rack::Utils.parse_query(location.query)
      assert_equal "accounts.google.com", location.host
      assert_equal admin_google_callback_url, query["redirect_uri"]
      assert_equal %w[analytics.readonly webmasters.readonly], query["scope"].split.map { |scope| scope.split("/").last }
      assert_equal [ "offline", "consent", "S256" ], query.values_at("access_type", "prompt", "code_challenge_method")

      stub_google_token(body: { access_token: "ya29", refresh_token: "1//secret-refresh", scope: query["scope"], refresh_token_expires_in: 604_799 })
      stub_request(:get, /accountSummaries/).to_return(json(accountSummaries: [ { displayName: "帳戶", propertySummaries: [ { property: "properties/123", displayName: "商店" } ] } ]))
      stub_request(:get, /dataStreams/).to_return(json(dataStreams: [ { webStreamData: { measurementId: "G-ABC123DEF4" } } ]))
      stub_request(:get, %r{webmasters/v3/sites\z}).to_return(json(siteEntry: [ { siteUrl: "sc-domain:other.com", permissionLevel: "siteOwner" }, { siteUrl: "sc-domain:example.com", permissionLevel: "siteFullUser" }, { siteUrl: "https://no.example/", permissionLevel: "siteUnverifiedUser" } ]))

      assert_enqueued_with(job: Analytics::SyncJob, args: [ "google" ]) { get admin_google_callback_path, params: { state: query["state"], code: "4/abc" } }
      assert_redirected_to edit_admin_integration_path("google")

      integration = Integration.for("google")
      assert_equal "1//secret-refresh", integration.credentials["refresh_token"]
      assert_equal [ "properties/123", "sc-domain:example.com" ], integration.config.values_at("ga4_property", "search_site")
      assert_equal "G-ABC123DEF4", StoreSetting.current.ga4_measurement_id
      assert_requested(:post, "https://oauth2.googleapis.com/token") { |request|
        form = Rack::Utils.parse_query(request.body)
        form["code"] == "4/abc" && Base64.urlsafe_encode64(Digest::SHA256.digest(form["code_verifier"]), padding: false) == query["code_challenge"]
      }

      follow_redirect!
      assert_select ".notice", /這次的授權只能用到/
      assert_not_includes response.body, "GOCSPX-abcdefghijkl"
      assert_not_includes response.body, "1//secret-refresh"
    end

    test "state 不對、重複使用、或使用者取消，都不會換授權" do
      sign_in
      connect_google.update!(credentials: PlatformStubs::CLIENT)
      get admin_google_callback_path, params: { state: "forged", code: "4/abc" }
      assert_match(/已經過期/, flash[:alert])

      get admin_google_connect_path
      state = Rack::Utils.parse_query(URI.parse(response.location).query)["state"]
      get admin_google_callback_path, params: { state:, error: "access_denied" }
      assert_match(/按了取消/, flash[:alert])
      get admin_google_callback_path, params: { state:, code: "4/abc" }
      assert_match(/已經過期/, flash[:alert])
      assert_not_requested :post, "https://oauth2.googleapis.com/token"
      assert_not Integration.for("google").connected?
    end

    test "設定 Meta：貼上權杖後列出廣告帳號，權杖不再顯示" do
      sign_in
      stub_request(:get, "https://graph.facebook.com/v27.0/me/adaccounts").with(query: hash_including({}), headers: { "Authorization" => "Bearer #{PlatformStubs::META_TOKEN}" })
        .to_return(json(data: [ { account_id: "999", name: "甲" }, { account_id: "888", name: "乙" } ]))
      patch admin_integration_path("meta"), params: { credentials: { access_token: " #{PlatformStubs::META_TOKEN}\n" }, connect: "1" }
      assert_match(/找到 2 個廣告帳號/, flash[:notice])
      assert_equal :choosing, Integration.for("meta").state

      stub_request(:get, "https://graph.facebook.com/v27.0/act_888/adspixels").with(query: hash_including({})).to_return(json(data: [ { id: "123456789012345", name: "像素" } ]))
      assert_enqueued_with(job: Analytics::SyncJob, args: [ "meta" ]) { patch admin_integration_path("meta"), params: { config: { ad_account: "act_888", send_purchases: "1" }, store: { meta_pixel_id: "" } } }
      assert_equal "123456789012345", StoreSetting.current.meta_pixel_id
      assert_equal true, Integration.for("meta").config["send_purchases"]

      get edit_admin_integration_path("meta")
      assert_not_includes response.body, PlatformStubs::META_TOKEN
    end

    test "格式不對的內容不會存，也不會拿去組網址" do
      sign_in
      connect_google
      patch admin_integration_path("google"), params: { config: { ga4_property: "properties/123/../456" }, store: { ga4_measurement_id: "<script>" } }
      assert_response :unprocessable_content
      assert_select ".form-errors li", minimum: 2
      assert_equal "properties/123", Integration.for("google").config["ga4_property"]
      assert StoreSetting.current.ga4_measurement_id.blank?
    end

    test "中斷連接會撤銷並刪除授權" do
      sign_in
      connect_google
      revoke = stub_request(:post, "https://oauth2.googleapis.com/revoke").to_return(status: 200, body: "{}")
      delete admin_integration_path("google")
      assert_requested revoke
      assert_empty Integration.for("google").credentials
      assert_not Integration.for("google").enabled?
    end

    test "店務可以看數據，但不能碰串接設定" do
      sign_in(role: "manager")
      get admin_analytics_path
      assert_response :success
      get edit_admin_integration_path("google")
      assert_response :forbidden
      get admin_google_connect_path
      assert_response :forbidden
    end

    test "改設定要在 15 分鐘內確認過身分" do
      user = sign_in
      lose_elevation(user)
      patch admin_integration_path("meta"), params: { credentials: { access_token: PlatformStubs::META_TOKEN } }
      assert_redirected_to new_admin_elevation_path
      assert_not Integration.for("meta").connected?
    end

    test "數據頁在沒有任何資料時也打得開" do
      sign_in
      get admin_analytics_path(days: "abc")
      assert_response :success
      assert_select ".ledger__plot--missing", 3
      assert_select "a", text: "去連接"
    end
  end
end
