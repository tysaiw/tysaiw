module Payments
  # 測試連線：用存好的金鑰向金流查一筆不存在的訂單。查得到「沒有這筆」，就代表金鑰與網路都沒問題。
  # 失敗時說清楚是哪一段出問題、下一步要做什麼。
  module Check
    module_function

    # 回傳 [成功與否, 說明]
    def call(provider, test_mode:)
      ok, message = attempt(provider, test_mode)
      provider.record_check!(test_mode:, ok:, message:)
      PaymentEvent.record!(provider: provider.code, kind: "check", outcome: message, payload: { mode: test_mode ? "測試" : "正式" })
      [ ok, message ]
    end

    def attempt(provider, test_mode)
      return [ false, "金鑰還沒填完整" ] unless provider.configured?(test_mode:)

      [ true, provider.gateway(test_mode:).check ]
    rescue Gateways::InvalidSignature
      [ false, "金流有回應，但檢查碼對不起來。HashKey 或 HashIV 貼錯，或是少複製到一碼" ]
    rescue Gateways::OutcomeUnknown => error
      [ false, "金流主機沒有正常回應，請過幾分鐘再試（#{error.message}）" ]
    rescue Gateways::Rejected => error
      [ false, explain(provider, error, test_mode) ]
    # 金鑰長度不對時，加密會直接失敗
    rescue OpenSSL::Cipher::CipherError, ArgumentError
      [ false, "金鑰的長度不對，請重新複製，前後不要有空白" ]
    end

    def explain(provider, error, test_mode)
      if error.code == "connect"
        host = URI.parse(provider.gateway_class::HOSTS.fetch(test_mode)).host
        return "這台主機連不到 #{host}。請確認主機的防火牆允許對外的 HTTPS 連線"
      end

      other = test_mode ? "正式" : "測試"
      "#{error.message}。另外請確認這組金鑰不是#{other}環境的"
    end
    private_class_method :attempt, :explain
  end
end
