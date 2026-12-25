# 版型的顏色與字型，輸出成 CSS 變數。
# 內容安全政策不允許行內樣式，所以用一個獨立的樣式檔，網址帶內容雜湊以便長期快取
class ThemeStylesheetsController < ApplicationController
  include AdminIdentity
  include ThemeContext

  def show
    if preview?
      response.headers["Cache-Control"] = "no-store"
    else
      expires_in params[:v] == theme_digest ? 1.year : 5.minutes, public: true
    end
    render plain: ThemeKit::Tokens.to_css(theme_document.tokens), content_type: "text/css"
  end
end
