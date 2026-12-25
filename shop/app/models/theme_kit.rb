# 版型引擎。
#
# 一份版型就是一個 JSON 文件：設計樣式（tokens）加上每種頁面要放哪些區塊。
# 區塊有哪些設定、每個設定能填什麼，全部宣告在 ThemeKit::Library；
# 存檔時照宣告逐一檢查，後台編輯器的表單也由同一份宣告產生。
#
# 新增一種區塊：在 Library 加一段宣告，再寫一個 app/views/sections/_名稱.html.erb。
module ThemeKit
  TEMPLATES = {
    "home" => "首頁", "product" => "商品頁", "artwork" => "作品頁", "collection" => "系列頁", "page" => "內容頁"
  }.freeze
  GROUPS = { "header" => %w[announcement header], "footer" => %w[footer] }.freeze

  module_function

  def section_type(key) = Library.sections[key.to_s]

  # 宣告改過以後，舊文件在讀取時會重新檢查一次，補上新欄位
  def schema_version
    @schema_version ||= Digest::SHA256.hexdigest([ Library.sections.values.map(&:to_schema), Tokens.schema ].to_json).first(12)
  end

  def new_id = SecureRandom.alphanumeric(8).downcase
end
