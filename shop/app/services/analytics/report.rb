module Analytics
  # 數據頁的內容。訂單與營收取自自己的資料庫，流量、搜尋與廣告取自每天抓回來的數據。
  #
  # 期間一律算到昨天。今天還沒過完，放進來走勢的尾巴永遠像突然下跌。
  class Report
    SPANS = { 7 => "近 7 天", 28 => "近 28 天", 90 => "近 90 天" }.freeze

    # 一種數字的逐日紀錄。沒有資料的日子是 nil，和 0 不一樣
    class Series
      def initialize(values) = @values = values

      def daily(range) = range.map { |date| @values[date] }
      def total(range) = daily(range).compact.then { |days| days.sum if days.any? }
      def last_day(range) = range.to_a.reverse.find { |date| @values[date] }

      # 用每天平均比較，資料晚幾天到齊時才不會看起來像變少。前期資料不到一半就不比
      def change(range, previous)
        now, before = average(range), average(previous)
        return if now.nil? || before.nil? || before.zero? || daily(previous).compact.size * 2 < previous.count

        now / before - 1
      end

      private
        def average(range) = daily(range).compact.then { |days| days.sum / days.size.to_f if days.any? }
    end

    Paid = Data.define(:date, :total, :attribution, :quoted)

    attr_reader :days, :range

    def initialize(days:, today: Time.zone.today)
      @days = SPANS.key?(days) ? days : 28
      @range = (today - @days)..(today - 1)
      @previous = (today - @days * 2)..(today - @days - 1)
    end

    def revenue = @revenue ||= Series.new(zeros.merge(paid.group_by(&:date).transform_values { |orders| orders.sum(&:total) }))
    def orders = @orders ||= Series.new(zeros.merge(paid.group_by(&:date).transform_values(&:size)))
    def sessions = external("ga4", "sessions")
    def clicks = external("gsc", "clicks")
    def impressions = external("gsc", "impressions")
    def spend = external("meta", "spend")

    def change(series) = series.change(range, @previous)
    def total(series) = series.total(range)

    def average_order
      count = total(orders)
      total(revenue) / count if count.positive?
    end

    # 只算有 GA4 資料的日子，兩邊的分母才一致
    def conversion_rate
      visits = total(sessions)
      return if visits.nil? || visits.zero?

      range.sum { |date| sessions.daily(date..date).first ? orders.daily(date..date).first : 0 } / visits.to_f
    end

    # 每花 1 元廣告，全店收進幾元。廣告帳號不是用台幣計價就不能這樣除
    def revenue_per_spend
      cost = total(spend)
      total(revenue) / cost.to_f if cost&.positive? && spend_currency == "TWD"
    end

    def spend_currency = @spend_currency ||= Integration.for("meta").config["currency"].presence || "TWD"

    # 從逛到買，每一步剩下多少
    def funnel
      return if total(sessions).nil?

      [ [ "造訪", total(sessions) ], [ "放進購物車", total(external("ga4", "add_to_carts")) ], [ "開始結帳", total(external("ga4", "checkouts")) ], [ "付款完成", total(orders) ] ]
    end

    # [["Meta 廣告", 訂單數, 營收], …]，第 8 名之後併成「其他」
    def order_sources
      @order_sources ||= begin
        rows = current.group_by { |order| OrderSource.label(order.attribution, quote: order.quoted) }.map { |name, list| [ name, list.size, list.sum(&:total) ] }.sort_by { |row| [ -row[2], -row[1] ] }
        rest = rows.drop(7)
        rest.size > 1 ? rows.first(7) << [ "其他", rest.sum { |row| row[1] }, rest.sum { |row| row[2] } ] : rows
      end
    end

    def orders_from_meta = current.count { |order| !order.quoted && OrderSource.from_meta?(order.attribution) }

    # 商品金額，不含運費，也沒有扣掉退款
    def products
      @products ||= sold_items.group(:product_id, :title).order(Arel.sql("SUM(unit_price * quantity) DESC")).limit(8).pluck(:product_id, :title, Arel.sql("SUM(quantity)"), Arel.sql("SUM(unit_price * quantity)"))
    end

    def revenue_by_kind
      sums = sold_items.group(:kind).sum(Arel.sql("unit_price * quantity"))
      Product::KINDS.filter_map { |kind, label| [ kind, label, sums[kind] ] if sums[kind].to_i.positive? }
    end

    def inquiries
      scope = Inquiry.where(created_at: span_of(range))
      { received: scope.count, quoted: scope.where.associated(:quotes).distinct.count, won: scope.where(status: "won").count }
    end

    def snapshot(source, kind) = MetricSnapshot.rows(source, kind, days)
    def updated_at(source) = MetricDay.where(source:).maximum(:updated_at)
    def data?(source) = (@has_data ||= Hash.new { |known, name| known[name] = MetricDay.where(source: name).exists? })[source]

    private
      def everything = @previous.begin..range.end
      def zeros = everything.index_with(0)
      def span_of(dates) = dates.begin.beginning_of_day..dates.end.end_of_day
      def current = @current ||= paid.select { |order| range.cover?(order.date) }
      def sold_items = OrderItem.joins(:order).merge(Order.real.paid.where(paid_at: span_of(range)))

      # 以付款時間計算，扣掉已退款
      def paid
        @paid ||= Order.real.paid.where(paid_at: span_of(everything)).pluck(:paid_at, :total, :refunded_total, :attribution, :quote_id)
          .map { |time, total, refunded, attribution, quote_id| Paid.new(date: time.in_time_zone.to_date, total: total - refunded, attribution:, quoted: quote_id.present?) }
      end

      def external(source, key)
        @metrics ||= {}
        rows = @metrics[source] ||= MetricDay.where(source:).between(everything).pluck(:date, :data).to_h
        (@external ||= {})[[ source, key ]] ||= Series.new(rows.transform_values { |data| data[key].to_i })
      end
  end
end
