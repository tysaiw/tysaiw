# 這些欄位不會出現在 log。金流回呼的內容另外記在 payment_events，敏感欄位遮罩後才存。
Rails.application.config.filter_parameters += [
  :passw, :email, :secret, :token, :_key, :crypt, :salt, :certificate, :otp, :ssn, :cvv, :cvc,
  :phone, :recipient, :address, :tax_id, :carrier, :credentials, :recovery, :message, :note,
  /\Aname\z/, /customer_name/i, /\Acode\z/, /\Astate\z/,
  /TradeInfo/i, /TradeSha/i, /CheckMacValue/i, /HashKey/i, /HashIV/i, /vAccount/i, /PaymentNo/i, /card\dno/i
]
