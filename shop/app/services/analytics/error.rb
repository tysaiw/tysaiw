module Analytics
  # 串接失敗。訊息直接給店主看，所以要寫清楚是哪裡、怎麼改
  class Error < StandardError
    attr_reader :code

    def initialize(message, code: nil)
      super(message)
      @code = code
    end

    # 斷線或對方忙線，晚點重試就可能會好
    def temporary? = code.in?(%w[network busy])
  end
end
