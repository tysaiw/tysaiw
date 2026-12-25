module Analytics
  module Google
    # 用店主自己的 Google 帳號授權，只要求唯讀。拿到的 refresh token 加密存在 integrations
    class Authorization
      AUTHORIZE_URL = "https://accounts.google.com/o/oauth2/v2/auth"
      TOKEN_URL = "https://oauth2.googleapis.com/token"
      REVOKE_URL = "https://oauth2.googleapis.com/revoke"
      SCOPES = {
        "ga4" => "https://www.googleapis.com/auth/analytics.readonly",
        "search" => "https://www.googleapis.com/auth/webmasters.readonly"
      }.freeze

      def initialize(integration)
        @integration = integration
      end

      # prompt=consent 才會每次都給 refresh token；PKCE 讓授權碼就算外流也不能用
      def url(redirect_uri:, state:, verifier:)
        query = {
          client_id: credentials["client_id"], redirect_uri:, response_type: "code", scope: SCOPES.values.join(" "),
          access_type: "offline", prompt: "consent", state:,
          code_challenge: Base64.urlsafe_encode64(OpenSSL::Digest::SHA256.digest(verifier), padding: false), code_challenge_method: "S256"
        }
        "#{AUTHORIZE_URL}?#{query.to_query}"
      end

      def exchange!(code:, redirect_uri:, verifier:)
        data = token_request(grant_type: "authorization_code", code:, redirect_uri:, code_verifier: verifier)
        raise Error.new("Google 沒有給長期授權，請再連接一次", code: "no_refresh_token") if data["refresh_token"].blank?

        granted = data["scope"].to_s.split
        lifetime = data["refresh_token_expires_in"].to_i
        @integration.credentials = credentials.merge("refresh_token" => data["refresh_token"])
        @integration.config = @integration.config.merge(
          "granted" => SCOPES.select { |_, scope| granted.include?(scope) }.keys, "connected_at" => Time.current.iso8601,
          "expires_at" => (lifetime.seconds.from_now.iso8601 if lifetime.positive?)
        )
        @integration.last_error = nil
        @integration.save!
        @access_token = data["access_token"]
      end

      def access_token
        @access_token ||= token_request(grant_type: "refresh_token", refresh_token: credentials["refresh_token"]).fetch("access_token")
      end

      # 移除串接時一併撤銷，Google 那邊也不再留著授權。撤銷失敗不影響本地刪除
      def revoke
        Http.post_form(REVOKE_URL, token: credentials["refresh_token"]) if credentials["refresh_token"].present?
      rescue Error
        nil
      end

      private
        def credentials = @integration.credentials

        def token_request(**fields)
          response = Http.post_form(TOKEN_URL, fields.merge(credentials.slice("client_id", "client_secret").symbolize_keys))
          return response.body if response.ok? && response.body["access_token"].present?

          raise Error.new(explain(response), code: response.status >= 500 ? "busy" : response.body["error"].to_s)
        end

        def explain(response)
          case response.body["error"]
          when "invalid_grant"
            "Google 的授權已經失效，請重新連接。如果大約每週都會失效，是因為 OAuth 同意畫面還停在「測試中」，到 Google Cloud 的「目標對象」按「發布應用程式」就不會了"
          when "invalid_client", "unauthorized_client" then "用戶端 ID 或密鑰不對，請回 Google Cloud 的「用戶端」頁面重新複製"
          when "redirect_uri_mismatch" then "重新導向 URI 不一致。把這一頁顯示的網址，原封不動貼到 Google Cloud 的「已授權的重新導向 URI」"
          else "Google 沒有接受授權（#{response.body["error"].presence || response.status}），請稍後再試"
          end
        end
    end
  end
end
