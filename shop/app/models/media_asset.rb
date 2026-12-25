# 圖片素材。上傳後一律重新編碼：移除 EXIF（含拍攝地點）、限制尺寸、轉成 WebP。
# 原始大圖不會有公開網址，前台只拿得到 SIZES 裡的縮圖。
class MediaAsset < ApplicationRecord
  SIZES = { "thumb" => 360, "small" => 720, "medium" => 1200, "large" => 2000 }.freeze
  ACCEPTED_TYPES = %w[image/jpeg image/png image/webp image/gif].freeze
  MAX_BYTES = 25.megabytes
  MAX_PIXELS = 100_000_000
  MASTER_EDGE = 4000

  class InvalidUpload < StandardError; end

  has_one_attached :file

  belongs_to :uploaded_by, class_name: "User", optional: true
  has_many :product_images, dependent: :destroy
  has_many :products, through: :product_images

  before_validation(on: :create) { self.public_id ||= SecureRandom.alphanumeric(16).downcase }

  validates :alt, length: { maximum: 200 }
  validates :filename, presence: true

  scope :recent, -> { order(id: :desc) }

  class << self
    def ingest!(upload, alt: "", user: nil)
      io = upload.respond_to?(:tempfile) ? upload.tempfile : upload
      name = upload.respond_to?(:original_filename) ? upload.original_filename : File.basename(io.path)
      raise InvalidUpload, "檔案是空的" if io.size.zero?
      raise InvalidUpload, "檔案超過 #{MAX_BYTES / 1.megabyte} MB" if io.size > MAX_BYTES

      # 只看檔案內容判斷類型，不相信副檔名與瀏覽器宣告的 Content-Type
      io.rewind
      raise InvalidUpload, "只接受 JPG、PNG、WebP、GIF 圖片" unless ACCEPTED_TYPES.include?(Marcel::MimeType.for(io))

      image = decode(io.path)
      data = image.webpsave_buffer(Q: 90, strip: true)
      basename = File.basename(name.to_s, ".*").gsub(/[^\p{Word}\- ]/u, "").strip.first(80).presence || "image"

      transaction do
        asset = create!(filename: "#{basename}.webp", alt:, width: image.width, height: image.height,
          byte_size: data.bytesize, dominant_color: average_color(image), uploaded_by: user)
        asset.file.attach(io: StringIO.new(data), filename: asset.filename, content_type: "image/webp", identify: false)
        asset
      end
    end

    private
      def decode(path)
        header = Vips::Image.new_from_file(path, access: :sequential)
        raise InvalidUpload, "圖片像素過大" if header.width * header.height > MAX_PIXELS

        # thumbnail 會依 EXIF 轉正並轉成 sRGB，再縮到母檔上限
        Vips::Image.thumbnail(path, MASTER_EDGE, height: MASTER_EDGE, size: :down, export_profile: "srgb").copy_memory
      rescue Vips::Error
        raise InvalidUpload, "圖片無法讀取，可能已損毀"
      end

      def average_color(image)
        flat = image.has_alpha? ? image.flatten(background: [ 255, 255, 255 ]) : image
        flat = flat.colourspace(:srgb)
        "#%02x%02x%02x" % flat.bandsplit.first(3).map { |band| band.avg.round.clamp(0, 255) }
      end
  end

  def variant(size)
    edge = SIZES.fetch(size)
    file.variant(resize_to_limit: [ edge, edge ], format: :webp, saver: { quality: 82, strip: true })
  end

  # 給 srcset 用：只列出不超過母檔的尺寸
  def width_at(size)
    edge = SIZES.fetch(size)
    scale = [ edge.fdiv([ width, height ].max), 1 ].min
    (width * scale).round
  end

  def aspect = width.fdiv(height)

  # 還有哪些地方用到這張圖，刪除前給人看
  def used_in
    path = "%/media/#{public_id}/%"
    document = "%\"#{public_id}\"%"
    {
      "商品" => ProductImage.where(media_asset_id: id).or(ProductImage.where(product_id: Variant.where(media_asset_id: id).select(:product_id))).exists? || Product.where("description LIKE ?", path).exists?,
      "系列" => Collection.where(media_asset_id: id).or(Collection.where("description LIKE ?", path)).exists?,
      "頁面" => Page.where("body LIKE ?", path).exists?,
      "版型" => Theme.where("draft::text LIKE :document OR published::text LIKE :document OR draft::text LIKE :path OR published::text LIKE :path", document:, path:).exists?,
      "商店設定" => StoreSetting.where(social_image_id: id).exists?
    }.select { |_, used| used }.keys
  end
end
