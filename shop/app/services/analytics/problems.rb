module Analytics
  # 收集每一步的失敗。一步失敗不影響其他步驟；同樣的原因（例如授權失效）合併成一句
  class Problems
    def initialize = @list = []

    def attempt(name)
      yield
    rescue Error => error
      @temporary ||= error.temporary?
      @list << [ name, error.message ]
      nil
    end

    def any? = @list.any?
    def none? = @list.empty?
    def size = @list.size
    def temporary? = @temporary || false
    def to_s = @list.group_by(&:last).map { |message, failed| "#{failed.map(&:first).join("、")}：#{message}。" }.join
  end
end
