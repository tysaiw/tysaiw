module Analytics
  module Meta
    # Marketing API（讀成效）與 Conversions API（回傳購買）
    class Client
      BASE = "https://graph.facebook.com/v27.0"
      # 廣告管理員畫面上的「購買」是 omni_purchase；沒有這一項時依序往下找
      PURCHASE_TYPES = %w[omni_purchase purchase offsite_conversion.fb_pixel_purchase].freeze
      FIELDS = %w[spend impressions inline_link_clicks actions action_values].freeze

      def initialize(access_token)
        @access_token = access_token
      end

      # [["act_123", "名稱"], …]
      def ad_accounts
        rows = get("me/adaccounts", fields: "account_id,name", limit: 100)["data"]
        Array(rows).map { |account| [ "act_#{account["account_id"]}", account["name"].to_s ] }
      end

      def pixels(account)
        Array(get("#{account}/adspixels", fields: "id,name", limit: 50)["data"]).map { |pixel| [ pixel["id"].to_s, pixel["name"].to_s ] }
      end

      def account(id) = get(id, fields: "name,currency,timezone_name")

      def spend_by_day(account, range)
        insights(account, range, level: "account", time_increment: 1, fields: FIELDS.join(","), limit: 400).to_h { |row| [ Date.iso8601(row["date_start"]), numbers(row) ] }
      end

      def campaigns(account, range)
        insights(account, range, level: "campaign", fields: [ "campaign_name", *FIELDS ].join(","), limit: 200)
          .map { |row| { "name" => row["campaign_name"].to_s }.merge(numbers(row)) }.sort_by { |row| -row["spend"] }.first(30)
      end

      def send_events(pixel_id, events, test_event_code: nil)
        body = { data: events, access_token: @access_token, test_event_code: test_event_code.presence }.compact
        check(Http.post_json("#{BASE}/#{pixel_id}/events", body))
      end

      private
        def insights(account, range, **params)
          span = { since: range.begin.iso8601, until: range.end.iso8601 }.to_json
          Array(get("#{account}/insights", time_range: span, use_unified_attribution_setting: true, **params)["data"])
        end

        def numbers(row)
          {
            "spend" => row["spend"].to_f.round, "impressions" => row["impressions"].to_i, "clicks" => row["inline_link_clicks"].to_i,
            "purchases" => purchase(row["actions"]).round, "purchase_value" => purchase(row["action_values"]).round
          }
        end

        def purchase(actions)
          values = Array(actions).to_h { |action| [ action["action_type"], action["value"].to_f ] }
          values.values_at(*PURCHASE_TYPES).compact.first || 0
        end

        def get(path, **params) = check(Http.get("#{BASE}/#{path}", params:, headers: { "Authorization" => "Bearer #{@access_token}" }))

        def check(response)
          return response.body if response.ok? && !response.body.key?("error")

          error = response.body["error"].then { |value| value.is_a?(Hash) ? value : {} }
          code = error["code"].to_i
          raise Error.new(explain(code, error, response.status), code: (response.status >= 500 || code.in?([ 1, 2, 4, 17, 32, 613, 80_000, 80_004 ])) ? "busy" : code.to_s)
        end

        def explain(code, error, status)
          case code
          when 190 then "權杖失效了。請到 Meta 企業管理平台的「系統用戶」重新產生，有效期限選「永不到期」"
          when 10, 200..299 then "這個權杖沒有權限。請確認系統用戶有被指派這個廣告帳號與像素，產生權杖時也勾了 ads_read"
          when 4, 17, 32, 613, 80_000, 80_004 then "Meta 的用量到上限了，過一陣子會自動再試"
          when 1, 2 then "Meta 暫時沒有回應，過一陣子會自動再試"
          when 100 then "Meta 找不到選取的廣告帳號或像素，或權杖沒有權限看到它：#{message_of(error)}"
          else status >= 500 ? "Meta 暫時沒有回應，過一陣子會自動再試" : "Meta 沒有接受請求：#{message_of(error)}"
          end
        end

        # Meta 的錯誤訊息有時會把權杖原文寫進去，存檔與顯示之前先拿掉
        def message_of(error)
          (error["error_user_msg"].presence || error["message"]).to_s.gsub(@access_token, "（權杖）").gsub(/EAA\w{20,}/, "（權杖）").first(200)
        end
    end
  end
end
