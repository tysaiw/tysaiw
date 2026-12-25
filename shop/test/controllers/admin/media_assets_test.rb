require "test_helper"

module Admin
  class MediaAssetsTest < ActionDispatch::IntegrationTest
    setup { sign_in(role: "editor") }

    test "上傳後重新編碼，拍攝地點之類的資料不留" do
      image = Vips::Image.black(800, 600, bands: 3).copy(interpretation: :srgb).mutate { |copy| copy.set_type!(GObject::GSTR_TYPE, "exif-ifd3-GPSLatitude", "25/1 2/1 0/1") }
      assert_difference("MediaAsset.count") { upload(image.write_to_buffer(".jpg"), "../../../IMG_0001 <b>.jpg") }
      assert_response :created
      asset = MediaAsset.last
      stored = asset.file.download
      assert_equal "image/webp", Marcel::MimeType.for(StringIO.new(stored))
      assert_empty Vips::Image.new_from_buffer(stored, "").get_fields.grep(/exif|gps|xmp/i)
      assert_no_match(%r{[/<>]}, asset.filename)
      assert_equal [ 800, 600 ], [ asset.width, asset.height ]

      get media_path(asset.public_id, "thumb")
      assert_response :ok
      assert_equal "image/webp", response.media_type
      assert_match(/immutable/, response.headers["Cache-Control"])
    end

    test "假裝成圖片的檔案不收" do
      svg = %(<svg xmlns="http://www.w3.org/2000/svg"><script>alert(1)</script></svg>)
      { "page.jpg" => "<html><script>alert(1)</script></html>", "logo.svg" => svg, "logo.png" => svg, "broken.png" => "\x89PNG\r\n\x1A\n壞掉", "empty.jpg" => "", "run.gif" => "#!/bin/sh\necho 1" }.each do |name, content|
        assert_no_difference([ "MediaAsset.count", "ActiveStorage::Blob.count" ]) { upload(content, name) }
        assert_response :unprocessable_content, name
        assert_predicate response.parsed_body["error"], :present?
      end
    end

    test "還在用的圖片不能刪" do
      upload(Vips::Image.black(40, 40, bands: 3).write_to_buffer(".png"), "a.png")
      asset = MediaAsset.last
      product = create_product
      product.product_images.create!(media_asset: asset)
      assert_no_difference("MediaAsset.count") { delete admin_media_asset_path(asset) }
      assert_match(/商品/, flash[:alert])
      product.product_images.destroy_all
      assert_difference("MediaAsset.count", -1) { delete admin_media_asset_path(asset) }
    end

    test "原始檔沒有公開網址" do
      upload(Vips::Image.black(40, 40, bands: 3).write_to_buffer(".png"), "a.png")
      blob = MediaAsset.last.file.blob
      [ "/rails/active_storage/blobs/redirect/#{blob.signed_id}/a.webp", "/rails/active_storage/blobs/proxy/#{blob.signed_id}/a.webp" ].each do |path|
        get path
        assert_response :not_found
      end
    end

    private
      def upload(content, name)
        file = Tempfile.create([ "upload", File.extname(name) ], binmode: true).tap { |handle| handle.write(content.b) && handle.rewind }
        post admin_media_assets_path, params: { file: Rack::Test::UploadedFile.new(file, "image/jpeg", original_filename: name) }
      end
  end
end
