# 後台可填網址的欄位都經過這裡，擋掉 javascript: 與 data: 之類的網址
module SafeUrl
  module_function

  def valid?(value)
    url = value.to_s.strip
    return false if url.empty? || url.match?(/[\u0000-\u001f\u007f\\]/)
    return !url.start_with?("//") if url.start_with?("/", "#")

    uri = URI.parse(url.gsub(/[^\x00-\x7f]/) { |char| ERB::Util.url_encode(char) })
    case uri.scheme&.downcase
    when "http", "https" then uri.host.present?
    when "mailto", "tel" then uri.opaque.present?
    else false
    end
  rescue URI::InvalidURIError
    false
  end

  def clean(value) = valid?(value) ? value.to_s.strip : ""
end
