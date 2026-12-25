module Inventory
  class InsufficientStock < StandardError
    attr_reader :shortages

    # shortages：[{ title:, requested:, available: }]
    def initialize(shortages)
      @shortages = shortages
      super(shortages.map { |row| "#{row[:title]} 剩 #{row[:available]} 件" }.join("、"))
    end
  end
end
