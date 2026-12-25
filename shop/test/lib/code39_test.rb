require "test_helper"

class Code39Test < ActiveSupport::TestCase
  test "每個字都是九條線、三條粗的，而且不重複" do
    assert_equal ("0".."9").to_a + ("A".."Z").to_a + %w[- . *], Code39::PATTERNS.keys
    Code39::PATTERNS.each_value { |pattern| assert_equal [ 9, 3 ], [ pattern.length, pattern.count("w") ] }
    assert_equal Code39::PATTERNS.size, Code39::PATTERNS.values.uniq.size
  end

  # * 是細黑、粗白、細黑、細白、粗黑、細白、粗黑、細白、細黑
  test "頭尾各有一個 * 與留白" do
    width, bars = Code39.bars("7")
    assert_equal [ [ 24, 2 ], [ 31, 2 ], [ 35, 5 ], [ 42, 5 ], [ 49, 2 ] ], bars.first(5)
    assert_equal bars.first(5).map(&:last), bars.last(5).map(&:last)
    assert_equal 15, bars.size
    assert_equal 24, width - bars.last.sum
  end

  test "畫不出來的內容不勉強畫" do
    [ nil, "", "abc", "12 34", "1*2", "條碼", "<svg>" ].each { |text| assert_nil Code39.bars(text), text.inspect }
  end
end
