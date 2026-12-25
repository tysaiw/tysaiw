# 超商代收用的 Code 39 條碼。金流只給號碼，條碼要自己畫，店員才刷得到。
# 每個字是 9 條黑白相間的線，w 粗、n 細，字與字之間留一條細的空白，頭尾各加一個 *。
module Code39
  NARROW = 2
  WIDE = 5
  # 兩側要留白，機器才分得出條碼從哪裡開始
  QUIET = 24
  PATTERNS = %w[
    0 nnnwwnwnn 1 wnnwnnnnw 2 nnwwnnnnw 3 wnwwnnnnn 4 nnnwwnnnw 5 wnnwwnnnn 6 nnwwwnnnn 7 nnnwnnwnw 8 wnnwnnwnn 9 nnwwnnwnn
    A wnnnnwnnw B nnwnnwnnw C wnwnnwnnn D nnnnwwnnw E wnnnwwnnn F nnwnwwnnn G nnnnnwwnw H wnnnnwwnn I nnwnnwwnn J nnnnwwwnn
    K wnnnnnnww L nnwnnnnww M wnwnnnnwn N nnnnwnnww O wnnnwnnwn P nnwnwnnwn Q nnnnnnwww R wnnnnnwwn S nnwnnnwwn T nnnnwnwwn
    U wwnnnnnnw V nwwnnnnnw W wwwnnnnnn X nwnnwnnnw Y wwnnwnnnn Z nwwnwnnnn - nwnnnnwnw . wwnnnnwnn * nwnnwnwnn
  ].each_slice(2).to_h.freeze

  module_function

  # 回傳 [整體寬度, 每條黑線的 [位置, 寬度]]；有畫不出來的字就回傳 nil
  def bars(text)
    return unless text.present? && text.chars.all? { |char| PATTERNS.key?(char) && char != "*" }

    x = QUIET
    lines = "*#{text}*".chars.flat_map do |char|
      black = PATTERNS.fetch(char).chars.each_with_index.filter_map do |size, index|
        width = size == "w" ? WIDE : NARROW
        x += width
        [ x - width, width ] if index.even?
      end
      x += NARROW
      black
    end
    [ x - NARROW + QUIET, lines ]
  end
end
