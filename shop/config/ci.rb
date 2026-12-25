# 在本機跑一次完整檢查：bin/ci
CI.run do
  step "安裝與資料庫", "bin/setup --skip-server"
  step "程式風格", "bin/rubocop"
  step "程式碼弱點掃描", "bin/brakeman --quiet --no-pager --exit-on-warn --exit-on-error"
  step "套件漏洞", "bin/bundler-audit check"
  step "前端套件漏洞", "bin/importmap audit"
  step "測試", "bin/rails test"
end
