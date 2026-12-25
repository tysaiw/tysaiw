# 每天清掉用不到的資料。金流往來紀錄留 180 天供查帳與爭議處理。
class HousekeepingJob < ApplicationJob
  def perform
    AdminSession.stale.delete_all
    Cart.stale.in_batches(of: 500).destroy_all
    PaymentEvent.where(created_at: ..180.days.ago).in_batches(of: 1000).delete_all
    AuditLog.where(created_at: ..2.years.ago).in_batches(of: 1000).delete_all
  end
end
