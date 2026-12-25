# 主機上的維護指令。都不需要登入後台，所以也能用在被鎖在外面的時候
namespace :shop do
  # 主機語系不是 UTF-8 時，環境變數裡的中文會帶著錯的編碼
  read = ->(name) { ENV[name].to_s.dup.force_encoding(Encoding::UTF_8).scrub("").strip }

  desc "產生正式環境需要的金鑰，貼進 .env 或主機的環境變數"
  task :secrets do
    puts <<~ENV
      SECRET_KEY_BASE=#{SecureRandom.hex(64)}
      DATA_ENCRYPTION_KEY=#{SecureRandom.hex(32)}
      POSTGRES_PASSWORD=#{SecureRandom.hex(24)}
    ENV
    warn "\nDATA_ENCRYPTION_KEY 用來加密顧客資料與金流金鑰，遺失就解不開了。請另外存一份，不要和資料庫備份放在一起。"
  end

  desc "建立擁有者帳號，或重設既有帳號的密碼：bin/rails shop:owner EMAIL=you@example.com NAME=王小明"
  task owner: :environment do
    email = read.call("EMAIL").downcase
    abort "請指定 EMAIL，例如：bin/rails shop:owner EMAIL=you@example.com NAME=王小明" if email.empty?

    user = User.find_or_initialize_by(email_address: email)
    created = user.new_record?
    password = SecureRandom.base58(18)
    user.assign_attributes(password:, active: true, role: "owner", name: read.call("NAME").presence || user.name.presence || "店主")
    abort user.errors.full_messages.join("\n") unless user.save

    user.admin_sessions.destroy_all
    AuditLog.record!(created ? "user.created" : "password.changed", subject: user, details: { "方式" => "主機指令" }, user: nil)
    puts "#{created ? "已建立" : "已重設"} #{user.name}（#{user.email_address}）"
    puts "密碼：#{password}"
    puts "這組密碼只顯示這一次。登入後請到「我的帳號」改掉。"
  end

  desc "把後台所有人登出。懷疑有人偷用帳號時使用"
  task sign_out_everyone: :environment do
    count = AdminSession.delete_all
    AuditLog.record!("session.cleared", details: { "方式" => "主機指令", "裝置" => "#{count} 個" }, user: nil)
    puts "已登出 #{count} 個裝置"
  end

  desc "手機遺失又沒有備援碼時，關閉帳號的兩步驟驗證：bin/rails shop:reset_two_factor EMAIL=you@example.com"
  task reset_two_factor: :environment do
    user = User.find_by(email_address: read.call("EMAIL").downcase) || abort("找不到這個 Email 的帳號")
    user.disable_two_factor!
    user.admin_sessions.destroy_all
    AuditLog.record!("two_factor.reset", subject: user, details: { "方式" => "主機指令" }, user: nil)
    puts "已關閉 #{user.email_address} 的兩步驟驗證，下次登入會要求重新設定。"
  end
end
