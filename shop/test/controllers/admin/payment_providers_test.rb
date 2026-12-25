require "test_helper"

module Admin
  class PaymentProvidersTest < ActionDispatch::IntegrationTest
    LIVE = { merchant_id: "3344556", hash_key: "LiveKey0LiveKey0", hash_iv: "LiveIV00LiveIV00" }.freeze

    setup do
      PaymentProvider.ensure_all!
      sign_in
    end

    test "一鍵填入綠界測試帳號，測試成功就能在前台試買" do
      stub_query
      post use_test_account_admin_payment_provider_path("ecpay")
      assert_match(/可以用了/, flash[:notice])
      assert_equal [ :testing, true ], [ provider.state, provider.check_result(test_mode: true)["ok"] ]
      follow_redirect!
      assert_response :ok
      get admin_payment_providers_path
      assert_response :ok
    end

    test "存進去的金鑰不會再出現在頁面、紀錄或稽核" do
      update(test: LIVE, state: "off")
      assert_redirected_to edit_admin_payment_provider_path("ecpay")
      get edit_admin_payment_provider_path("ecpay")
      [ LIVE[:hash_key], LIVE[:hash_iv] ].each do |secret|
        assert_not_includes response.body, secret
        assert_not_includes AuditLog.last.to_json, secret
      end
      assert_select "#test_merchant_id[value=?]", LIVE[:merchant_id]
      assert_select "#test_hash_key[placeholder$=?]", LIVE[:hash_key].last(3)
    end

    test "金鑰留空代表不改" do
      update(test: LIVE, state: "off")
      update(test: { merchant_id: "9999999", hash_key: "", hash_iv: "" }, state: "off")
      assert_equal({ "merchant_id" => "9999999", "hash_key" => LIVE[:hash_key], "hash_iv" => LIVE[:hash_iv] }, provider.credentials_for(true))
    end

    test "少複製一碼會直接說是哪一格、差幾碼" do
      update(test: LIVE.merge(hash_key: LIVE[:hash_key].chop), state: "off")
      assert_response :unprocessable_content
      assert_select ".form-errors, .errors", /HashKey.*15 碼/m
      assert_empty provider.credentials_for(true)
    end

    test "前後多複製的空白會自動去掉" do
      update(test: LIVE.transform_values { |value| " #{value}\n" }, state: "off")
      assert_equal LIVE.stringify_keys, provider.credentials_for(true)
    end

    test "正式金鑰沒通過測試，就不會切到正式收款" do
      stub_query(sign: false)
      update(live: LIVE, state: "live")
      assert_response :unprocessable_content
      assert_select "body", /還沒切到正式收款/
      assert_not_equal :live, provider.state

      stub_query
      update(live: LIVE, state: "live")
      assert_response :see_other
      assert_equal :live, provider.state
      assert_requested :post, %r{\Ahttps://payment\.ecpay\.com\.tw/Cashier/QueryTradeInfo}, times: 2
    end

    test "沒填金鑰或沒勾付款方式，不能啟用" do
      update(state: "testing", enabled_methods: [ "credit" ])
      assert_response :unprocessable_content
      update(test: LIVE, state: "testing", enabled_methods: [ "" ])
      assert_response :unprocessable_content
      assert_equal :off, provider.state
    end

    test "失敗時說清楚下一步" do
      update(test: LIVE, state: "testing", enabled_methods: [ "credit" ])
      { ->(stub) { stub.to_timeout } => /連不到 payment-stage\.ecpay\.com\.tw.*防火牆/, ->(stub) { stub.to_return(status: 500) } => /過幾分鐘再試/ }.each do |respond, message|
        respond.call(stub_request(:post, /QueryTradeInfo/))
        patch admin_payment_provider_path("ecpay"), params: { check: "test", provider: { state: "testing", enabled_methods: [ "credit" ] } }
        assert_match message, flash[:alert]
      end
    end

    test "正式環境只有登入的管理者看得到測試模式的金流" do
      enable_provider("ecpay")
      in_production_mode do
        assert_empty PaymentProvider.choices(amount: 500)
        assert_not_empty PaymentProvider.choices(amount: 500, staff: true)
      end
      assert_not_empty PaymentProvider.choices(amount: 500)
    end

    test "金額超出上下限的付款方式不會出現" do
      enable_provider("ecpay")
      keys = ->(amount) { PaymentProvider.choices(amount:).map(&:payment_method) }
      assert_includes keys.(500), "cvs"
      assert_not_includes keys.(68_000), "cvs"
      assert_not_includes keys.(68_000), "atm"
      assert_includes keys.(68_000), "credit"
    end

    private
      def provider = PaymentProvider.find_by!(code: "ecpay")
      def update(**attributes) = patch(admin_payment_provider_path("ecpay"), params: { provider: { enabled_methods: [ "credit" ] }.merge(attributes) })

      # 綠界對不存在的訂單也會回一份有簽章的結果
      def stub_query(sign: true)
        stub_request(:post, /QueryTradeInfo/).to_return do |request|
          merchant = URI.decode_www_form(request.body).to_h["MerchantID"]
          keys = merchant == LIVE[:merchant_id] ? LIVE.values_at(:hash_key, :hash_iv) : Factories::ECPAY.values_at("hash_key", "hash_iv")
          fields = { "MerchantID" => merchant, "MerchantTradeNo" => "", "TradeStatus" => "10200047", "TradeAmt" => "0", "ItemName" => "" }
          fields["CheckMacValue"] = sign ? Gateways::Ecpay.check_mac_value(fields, *keys) : "0" * 64
          { body: fields.map { |key, value| "#{key}=#{value}" }.join("&") }
        end
      end
  end
end
