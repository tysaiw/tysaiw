module Gateways
  # 直接匯款到店家帳戶，由後台人工確認入帳。
  # ATM 虛擬帳號單筆上限是 49,999 元，高價原作通常走這條。
  class BankTransfer < Base
    @code = "bank_transfer"
    @label = "銀行匯款"
    @credential_fields = [
      Field.new(key: "bank_code", label: "銀行代碼", hint: "3 碼，例如 822", pattern: '\d{3}', secret: false),
      Field.new(key: "bank_name", label: "銀行與分行", secret: false),
      Field.new(key: "account_number", label: "帳號", hint: "6 到 20 碼數字", pattern: '[\d-]{6,20}', secret: false),
      Field.new(key: "account_name", label: "戶名", secret: false)
    ].freeze
    @payment_methods = { "transfer" => PaymentMethod.new(label: "銀行匯款", offline: true) }.freeze
    @console_urls = {}.freeze
    @public_test_credentials = nil
    @setup_steps = [
      "填入收款帳戶，顧客下單後會看到匯款資訊與期限。",
      "款項入帳後，到訂單頁按「登記收款」，系統才會扣庫存並通知顧客。"
    ].freeze
    MESSAGES = {}.freeze

    def start(payment, urls)
      payment.update!(status: "awaiting", bank_code: credential(:bank_code), virtual_account: credential(:account_number),
        data: { "bank_name" => credential(:bank_name), "account_name" => credential(:account_name) })
      Redirect.link(urls.fetch(:back))
    end

    def query(payment) = Result.new(outcome: :pending, merchant_trade_no: payment.merchant_trade_no)

    def refund(_payment, _amount)
      raise Rejected.new("匯款訂單請直接匯回給顧客，再登記人工退款", code: "manual")
    end

    def check = "帳戶資料已填寫，這種方式不需要連線測試"
  end
end
