# 後台編輯器產生的 HTML 一律過濾後才存、輸出時再過濾一次。
# 只留排版標籤；圖片只能指向本站的 /media/，連結只能是 http(s)、mailto、tel 或站內路徑。
module RichText
  TAGS = %w[p div br strong b em i u del h1 h2 h3 h4 ul ol li blockquote a img figure figcaption hr span].freeze
  ATTRIBUTES = %w[href src alt width height].freeze
  MEDIA_PATH = %r{\A/media/[a-z0-9]{16}/(thumb|small|medium|large)\z}

  module_function

  def sanitize(html)
    return "" if html.blank?

    source = Nokogiri::HTML5.fragment(html.to_s)
    source.css("script, style, template, iframe, svg, math").remove
    clean = Rails::HTML5::SafeListSanitizer.new.sanitize(source.to_html, tags: TAGS, attributes: ATTRIBUTES)
    fragment = Nokogiri::HTML5.fragment(clean)
    fragment.css("img").each { |node| node.remove unless node["src"].to_s.match?(MEDIA_PATH) }
    fragment.css("a").each do |node|
      if SafeUrl.valid?(node["href"])
        node["rel"] = "noopener" if node["href"].start_with?("http")
      else
        node.remove_attribute("href")
      end
    end
    fragment.to_html
  end

  def plain(html, length: 160)
    Nokogiri::HTML5.fragment(html.to_s).text.gsub(/\s+/, " ").strip.truncate(length)
  end
end
