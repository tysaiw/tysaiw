# 金流介面。每一家實作同一組方法，結帳與後台都不需要知道是哪一家：
#
#   start(payment, urls)         建立付款，回傳要把顧客帶去哪裡（Redirect）
#   parse_notification(params)   驗證簽章並解讀付款結果（Result）
#   query(payment)               主動查詢，補上漏掉的通知
#   refund(payment, amount)      退款
#   check                        用現有金鑰打一次查詢，確認串接可用
#
# 要加新的金流，新增一個類別並放進 REGISTRY 即可。
module Gateways
  class Error < StandardError; end

  # 簽章不符或內容無法解讀，整筆丟棄
  class InvalidSignature < Error; end

  # 送出後沒有得到明確結果（逾時、連線中斷）。錢可能已經動了，不能當成失敗處理
  class OutcomeUnknown < Error; end

  # 對方明確拒絕
  class Rejected < Error
    attr_reader :code

    def initialize(message, code: nil)
      @code = code
      super(message)
    end
  end

  # secret：存進去之後就不再完整顯示
  Field = Data.define(:key, :label, :hint, :pattern, :optional, :secret) do
    def initialize(key:, label:, hint: "", pattern: nil, optional: false, secret: true) = super
  end

  # offline：先取號再去繳費；slow：繳費後要 1 到 5 個工作天才會通知
  PaymentMethod = Data.define(:label, :offline, :slow, :min, :max) do
    def initialize(label:, offline: false, slow: false, min: 1, max: 100_000_000) = super
    def accepts?(amount) = amount.between?(min, max)
  end

  # form：以 POST 表單跳轉；link：一般連結跳轉
  Redirect = Data.define(:kind, :url, :fields) do
    def self.form(url, fields) = new(kind: :form, url:, fields:)
    def self.link(url) = new(kind: :link, url:, fields: {})
    def form? = kind == :form
  end

  # outcome：paid、awaiting（已取號）、pending、failed
  Result = Data.define(:outcome, :merchant_trade_no, :amount, :provider_trade_no, :paid_at, :channel, :card_last4, :auth_code,
    :failure_code, :failure_message, :simulated, :bank_code, :virtual_account, :store_code, :pay_before, :data) do
    def initialize(outcome:, merchant_trade_no:, amount: nil, provider_trade_no: nil, paid_at: nil, channel: nil, card_last4: nil,
      auth_code: nil, failure_code: nil, failure_message: nil, simulated: false, bank_code: nil, virtual_account: nil,
      store_code: nil, pay_before: nil, data: {})
      super
    end
  end

  RefundResult = Data.define(:reference, :note) do
    def initialize(reference: nil, note: "") = super
  end

  REGISTRY = {
    "ecpay" => "Gateways::Ecpay",
    "newebpay" => "Gateways::Newebpay",
    "line_pay" => "Gateways::LinePay",
    "bank_transfer" => "Gateways::BankTransfer"
  }.freeze

  module_function

  def codes = REGISTRY.keys
  def for(code) = REGISTRY.fetch(code).constantize
  def all = codes.map { |code| self.for(code) }
end
