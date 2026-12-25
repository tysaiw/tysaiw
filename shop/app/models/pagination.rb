# 簡單的分頁，前台與後台共用
class Pagination
  attr_reader :number, :per_page, :total_count

  def initialize(scope, page:, per_page:)
    @scope = scope
    @per_page = per_page
    @total_count = scope.except(:includes, :preload, :select, :order).count
    @number = page.to_i.clamp(1, total_pages)
  end

  def total_pages = [ (total_count.fdiv(per_page)).ceil, 1 ].max
  def records = @records ||= @scope.limit(per_page).offset((number - 1) * per_page).to_a
  def previous = number > 1 ? number - 1 : nil
  def next = number < total_pages ? number + 1 : nil
  def many? = total_pages > 1

  # 頁碼列：頭尾與目前頁附近，中間省略
  def window
    pages = [ 1, 2, number - 1, number, number + 1, total_pages - 1, total_pages ].uniq.select { |page| page.between?(1, total_pages) }.sort
    pages.each_with_object([]) { |page, list| list.push(*(list.last && page - list.last > 1 ? [ nil, page ] : [ page ])) }
  end
end
