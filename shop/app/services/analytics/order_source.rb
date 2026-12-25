module Analytics
  # 從下單時記下的來源，判斷這張訂單是從哪裡來的
  module OrderSource
    META = /\A(facebook|fb|instagram|ig|threads|meta|messenger|an|msg)\b|facebook\.com\z|instagram\.com\z|threads\.(net|com)\z|\Afb\.me\z/i
    GOOGLE = /\Agoogle\b/i
    SEARCH = /(\A|\.)(google|bing|yahoo|duckduckgo)\./i
    LINE = /\Aline\b|(\A|\.)line\.me\z|\Alin\.ee\z/i
    PAID = /\A(cpc|ppc|cpm|paid|ads?|display)|paid|_ads?\z/i

    module_function

    def label(attribution, quote: false)
      return "詢價成交" if quote

      source, medium, referrer = attribution.values_at("utm_source", "utm_medium", "referrer").map { |value| value.to_s.strip }
      paid = medium.match?(PAID)
      if attribution.values_at("gclid", "gbraid", "wbraid").any?(&:present?) || (paid && source.match?(GOOGLE)) then "Google 廣告"
      elsif source.match?(META) then paid ? "Meta 廣告" : "Facebook、Instagram"
      elsif source.match?(LINE) then "LINE"
      elsif medium.match?(/\Ae-?mail\z/i) then "電子報與信件"
      elsif source.present? then source.first(40)
      elsif attribution["fbclid"].present? || referrer.match?(META) then "Facebook、Instagram"
      elsif referrer.match?(LINE) then "LINE"
      elsif referrer.match?(SEARCH) then "搜尋引擎"
      elsif referrer.present? then referrer.delete_prefix("www.").first(60)
      else "直接輸入網址或不明"
      end
    end

    # 從 Facebook、Instagram 進站的訂單，不管有沒有付廣告費。用來和 Meta 自己回報的購買數對照
    def from_meta?(attribution) = label(attribution).in?([ "Meta 廣告", "Facebook、Instagram" ])
  end
end
