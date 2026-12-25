# 顧客個資與所有第三方金鑰在資料庫裡都是加密的。
# 三把 Active Record 加密金鑰由同一個 DATA_ENCRYPTION_KEY 推導，只需要保管一個值。
# 這個值遺失後，已加密的資料無法還原，請和資料庫備份分開保存。
root_key = ENV["DATA_ENCRYPTION_KEY"].presence

if root_key.nil?
  if Rails.env.production? && ENV["SECRET_KEY_BASE_DUMMY"].blank?
    raise "請設定 DATA_ENCRYPTION_KEY（執行 bin/rails shop:secrets 產生）"
  end
  root_key = "insecure-development-key-do-not-use-in-production"
elsif Rails.env.production? && root_key.length < 32
  raise "DATA_ENCRYPTION_KEY 太短，至少要 32 個字元"
end

derive = ->(purpose) { OpenSSL::HMAC.hexdigest("SHA256", root_key, "shop/active-record-encryption/#{purpose}") }

Rails.application.config.active_record.encryption.primary_key = derive.call("primary")
Rails.application.config.active_record.encryption.deterministic_key = derive.call("deterministic")
Rails.application.config.active_record.encryption.key_derivation_salt = derive.call("salt")
Rails.application.config.active_record.encryption.extend_queries = false
