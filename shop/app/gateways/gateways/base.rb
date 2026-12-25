module Gateways
  class Base
    class << self
      attr_reader :code, :label, :credential_fields, :payment_methods, :setup_steps, :console_urls, :public_test_credentials

      def method_label(key) = payment_methods[key]&.label || key
      def offline?(key) = payment_methods[key]&.offline || false
      def slow?(key) = payment_methods[key]&.slow || false
      # 顧客在金流的頁面上臨時改用的付款方式，沒有改就是 nil
      def switched_to(_channel) = nil
      def explain(code, fallback = nil) = self::MESSAGES[code.to_s] || fallback.presence || "錯誤代碼 #{code}"
    end

    attr_reader :credentials, :test_mode

    def initialize(credentials:, test_mode:)
      @credentials = credentials.with_indifferent_access
      @test_mode = test_mode
    end

    private
      def credential(key) = credentials[key].to_s
      def secure_equal?(left, right) = ActiveSupport::SecurityUtils.secure_compare(left.to_s, right.to_s)
      def taipei = ActiveSupport::TimeZone["Asia/Taipei"]

      def parse_time(value)
        text = value.to_s.strip
        text.empty? ? nil : taipei.parse(text)
      rescue ArgumentError
        nil
      end

      def store_name = StoreSetting.current.name
  end
end
