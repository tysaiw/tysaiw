module Analytics
  # 每天兩次，把已連接的平台更新一遍。暫時性的失敗隔一陣子再試，最多三次
  class SyncJob < ApplicationJob
    limits_concurrency to: 1, key: ->(code = nil, *) { "analytics-sync-#{code}" }, duration: 15.minutes if respond_to?(:limits_concurrency)

    def perform(code = nil, attempt = 1)
      return Integration.active.pluck(:code).each { |name| self.class.perform_later(name) } if code.nil?

      problems = Sync.call(Integration.for(code))
      self.class.set(wait: attempt * 20.minutes).perform_later(code, attempt + 1) if problems.temporary? && attempt < 3
    end
  end
end
