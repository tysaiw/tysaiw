require "test_helper"

module Admin
  class ThemesTest < ActionDispatch::IntegrationTest
    setup do
      @theme = Theme.create_from_preset!("plaster")
      @theme.activate!
      sign_in(role: "editor")
    end

    test "改草稿不影響前台，發佈後才換上，而且可以還原" do
      save { |document| hero(document)["settings"]["heading"] = "新的標題" }
      assert_response :ok
      get root_path
      assert_no_match "新的標題", response.body
      get root_path, params: { theme_preview: @theme.id }
      assert_match "新的標題", response.body

      publish
      get root_path
      assert_match "新的標題", response.body

      save { |document| hero(document)["settings"]["heading"] = "又改一次" }
      publish
      versions = @theme.theme_versions.to_a
      assert_equal 2, versions.size
      get admin_theme_theme_versions_path(@theme)
      assert_response :ok
      post restore_admin_theme_theme_version_path(@theme, versions.last)
      get root_path
      assert_match "又改一次", response.body, "還原只改草稿"
      publish
      get root_path
      assert_match "新的標題", response.body
    end

    test "兩個視窗同時改，後存的會被擋下來" do
      stale = @theme.lock_version
      save { |document| document["tokens"]["wall"] = "#112233" }
      patch draft_admin_theme_path(@theme), params: { lock_version: stale, document: @theme.draft }, as: :json
      assert_response :conflict
      post publish_admin_theme_path(@theme), params: { lock_version: stale }, as: :json
      assert_response :conflict
      assert_equal "#112233", @theme.reload.draft.dig("tokens", "wall")
    end

    test "內容只存得進宣告過的欄位" do
      save do |document|
        document["tokens"].merge!("wall" => "red;}body{display:none", "heading_font" => "../../evil", "corner" => "999", "base_size" => 9999, "extra" => "x")
        document["templates"]["home"] = [
          { "type" => "rich_text", "id" => "<script>", "settings" => { "heading" => "<script>alert(1)</script>", "body" => "<p onclick='x()'>好</p><script>alert(1)</script>", "unknown" => "x" } },
          { "type" => "hero", "settings" => { "button_link" => "javascript:alert(1)", "image" => "../../etc/passwd" } },
          { "type" => "main_product" }, { "type" => "no_such_section" }, "text", nil
        ]
        document["templates"]["product"] = []
      end
      assert_response :ok
      tokens = @theme.reload.draft["tokens"]
      assert_equal ThemeKit::Tokens::FIELDS.map(&:key).sort, tokens.keys.sort
      assert_match(/\A#\h{6}\z/, tokens["wall"])
      assert_equal [ "noto_sans", 19 ], tokens.values_at("heading_font", "base_size")
      home = @theme.draft.dig("templates", "home")
      assert_equal %w[rich_text hero], home.pluck("type")
      assert_match(/\A[a-z0-9]{8}\z/, home.first["id"])
      assert_no_match(/script|onclick|javascript|passwd|unknown/, home.map { |row| row.merge("settings" => row["settings"].except("heading")) }.to_json)
      assert_includes @theme.draft.dig("templates", "product").pluck("type"), "main_product", "商品頁一定要有購買區塊"

      publish
      get root_path
      assert_no_match "<script>alert(1)", response.body
      assert_match "&lt;script&gt;alert(1)", response.body
      get theme_stylesheet_path
      assert_no_match(/display:none/, response.body)
    end

    test "太大的內容不收" do
      patch draft_admin_theme_path(@theme), params: { lock_version: @theme.lock_version, document: { x: "a" * 500.kilobytes } }, as: :json
      assert_response :content_too_large
      patch draft_admin_theme_path(@theme), params: { lock_version: @theme.lock_version }, as: :json
      assert_response :unprocessable_content
    end

    test "每套範本都能新增、編輯、複製、換上，使用中的不能刪" do
      ThemeKit::Presets.all.each do |preset|
        post admin_themes_path, params: { preset: preset.key }
        theme = Theme.order(:id).last
        get editor_admin_theme_path(theme)
        assert_response :ok, preset.name
      end
      copy = Theme.order(:id).last
      post duplicate_admin_theme_path(copy)
      post activate_admin_theme_path(copy)
      assert_equal [ copy.id ], Theme.where(live: true).ids
      assert_no_difference("Theme.count") { delete admin_theme_path(copy) }
      assert_difference("Theme.count", -1) { delete admin_theme_path(@theme) }
      get admin_themes_path
      assert_response :ok
    end

    test "預覽草稿只給有設計權限的人" do
      save { |document| hero(document)["settings"]["heading"] = "祕密標題" }
      delete admin_session_path
      get root_path, params: { theme_preview: @theme.id }
      assert_no_match "祕密標題", response.body
      get theme_stylesheet_path(theme_preview: @theme.id)
      assert_match(/public/, response.headers["Cache-Control"])
    end

    private
      def hero(document) = document["templates"]["home"].find { |row| row["type"] == "wall_hero" }

      def save
        document = @theme.reload.draft.deep_dup
        yield document
        patch draft_admin_theme_path(@theme), params: { lock_version: @theme.lock_version, document: }, as: :json
      end

      def publish = post(publish_admin_theme_path(@theme), params: { lock_version: @theme.reload.lock_version }, as: :json)
  end
end
