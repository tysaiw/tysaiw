# 需要運算的錯誤訊息。Rails 預設會把範圍印成 0..1000000
range = lambda do |_key, count:, **|
  low, high = [ count.min, count.max ].map { |value| ActiveSupport::NumberHelper.number_to_delimited(value) }
  "要在 #{low} 到 #{high} 之間"
end

{ "zh-TW": { errors: { messages: { in: range } } } }
