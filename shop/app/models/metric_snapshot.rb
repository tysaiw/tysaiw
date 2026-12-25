# 排行類數據（熱門查詢、廣告活動、流量管道）。每個期間只留最新一份
class MetricSnapshot < ApplicationRecord
  def self.store!(source, kind, days, rows)
    upsert({ source:, kind:, days:, rows:, fetched_at: Time.current }, unique_by: %i[source kind days])
  end

  def self.rows(source, kind, days) = find_by(source:, kind:, days:)&.rows || []
end
