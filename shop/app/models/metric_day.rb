# 外部平台的每日數據。source：ga4、gsc、meta
class MetricDay < ApplicationRecord
  scope :between, ->(range) { where(date: range) }

  def self.store!(source, rows)
    return if rows.empty?

    now = Time.current
    upsert_all(rows.map { |date, data| { source:, date:, data:, created_at: now, updated_at: now } }, unique_by: %i[source date], update_only: %i[data])
  end
end
