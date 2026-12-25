# 展牆的配置，單位是公分。作品中心線離地 150 公分，是美術館常用的掛畫高度
class ArtWall
  EYE_LEVEL = 150
  FLOOR = 34
  MARGIN = 24
  MIN_SLOT = 64

  Piece = Data.define(:product, :x, :y, :width, :height, :slot_x, :slot_width) do
    def bottom = y + height
    def center = x + width / 2
    # 標題寫在作品正下方，太長會撞到隔壁，所以依可用寬度截短
    def label_length = ((slot_x + slot_width - x) / 7.4).floor.clamp(7, 24)
  end

  attr_reader :pieces, :width, :height, :floor_y

  def initialize(products, gap: 35, figure: "bench")
    @figure = figure
    @gap = gap
    sized = products.select { |product| product.wall_image && product.display_size }
    tallest = sized.map { |product| product.display_size.last }.max || 0
    headroom = [ 62, tallest / 2 + 14 ].max
    @floor_y = (headroom + EYE_LEVEL).round(1)
    @height = @floor_y + FLOOR

    cursor = MARGIN.to_f
    @pieces = sized.map do |product|
      piece_width, piece_height = product.display_size
      slot = [ piece_width, MIN_SLOT ].max
      piece = Piece.new(product:, x: (cursor + (slot - piece_width) / 2).round(1), y: (headroom - piece_height / 2).round(1),
        width: piece_width, height: piece_height, slot_x: cursor.round(1), slot_width: slot)
      cursor += slot + gap
      piece
    end
    @width = (cursor - gap + MARGIN).round(1)
  end

  def any? = pieces.any?

  # 長椅放在第二件作品前面，人站在兩件作品之間，不擋到標題
  def figure_x
    anchor = pieces[1] || pieces.first
    @figure == "person" ? (anchor.slot_x - @gap / 2.0 - 24).round(1) : (anchor.center - 70).round(1)
  end

  def figure = @figure unless @figure == "none"
end
