# 沒有金流帳號或沒有網路時，用模擬金流在本機跑完整個付款流程：
#
#   PAYMENT_SIMULATOR=1 bin/dev
#
# 程式放在 test/support，正式環境的映像檔不包含 test 目錄，也不會執行到這裡。
if Rails.env.local? && (Rails.env.test? || ENV["PAYMENT_SIMULATOR"] == "1")
  Rails.application.config.to_prepare do
    load Rails.root.join("test/support/payment_simulator.rb")
    PaymentSimulator.install! if ENV["PAYMENT_SIMULATOR"] == "1"
  end
end
