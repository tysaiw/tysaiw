module Admin
  # 版型列表與編輯器。編輯器每次修改都存成草稿，按下發佈顧客才看得到
  class ThemesController < BaseController
    permission :design
    before_action :load_theme, except: %i[index create]

    rescue_from ActiveRecord::StaleObjectError, with: :render_conflict

    def index
      @themes = Theme.ordered.to_a
      @presets = ThemeKit::Presets.all
    end

    def create
      preset = ThemeKit::Presets.find(params[:preset]) || raise(ActiveRecord::RecordNotFound)
      theme = Theme.create_from_preset!(preset.key, name: unused_name(preset.name))
      audit("theme.created", theme)
      redirect_to editor_admin_theme_path(theme), status: :see_other
    end

    def update
      if @theme.update(params.expect(theme: [ :name ]))
        audit("theme.updated", @theme)
        redirect_to admin_themes_path, notice: "已改名", status: :see_other
      else
        redirect_to admin_themes_path, alert: @theme.errors.full_messages.first, status: :see_other
      end
    end

    def destroy
      return redirect_to(admin_themes_path, alert: "使用中的版型不能刪除", status: :see_other) if @theme.live?

      @theme.destroy!
      audit("theme.deleted", @theme)
      redirect_to admin_themes_path, notice: "已刪除「#{@theme.name}」", status: :see_other
    end

    def activate
      @theme.activate!
      audit("theme.activated", @theme)
      redirect_to admin_themes_path, notice: "商店換成「#{@theme.name}」了", status: :see_other
    end

    def duplicate
      copy = @theme.duplicate!
      audit("theme.duplicated", copy, "來源" => @theme.name)
      redirect_to admin_themes_path, notice: "已複製成「#{copy.name}」", status: :see_other
    end

    def editor
      @state = ThemeEditorState.new(@theme, view: helpers).as_json
      render layout: "theme_editor"
    end

    # 編輯器自動存檔。帶著 lock_version，別的視窗先存過就回 409，不會互相蓋掉
    def draft
      return render(json: { error: "這份版型的內容太多了，請刪掉一些區塊" }, status: :content_too_large) if request.content_length.to_i > Theme::MAX_DOCUMENT_BYTES
      return render(json: { error: "沒有收到內容" }, status: :unprocessable_content) unless params[:document].is_a?(ActionController::Parameters)

      @theme.save_draft!(params[:document].to_unsafe_h, expected_version: params[:lock_version].to_i)
      render json: status_payload.merge(document: @theme.draft)
    end

    def publish
      raise ActiveRecord::StaleObjectError.new(@theme, "publish") if @theme.lock_version != params[:lock_version].to_i

      @theme.publish!(user: current_user)
      audit("theme.published", @theme)
      if !@theme.live? && params[:activate]
        @theme.activate!
        audit("theme.activated", @theme)
      end
      render json: status_payload
    end

    def discard
      @theme.discard_draft!
      audit("theme.discarded", @theme)
      redirect_to editor_admin_theme_path(@theme), status: :see_other
    end

    private
      def load_theme = @theme = Theme.find(params[:id])
      def status_payload = { lock_version: @theme.lock_version, unpublished: @theme.unpublished_changes?, live: @theme.live? }

      def unused_name(name)
        taken = Theme.pluck(:name)
        return name unless taken.include?(name)

        (2..).each { |number| "#{name} #{number}".then { |candidate| return candidate unless taken.include?(candidate) } }
      end

      def render_conflict
        render json: { error: "這份版型在別的視窗改過了", lock_version: Theme.find(params[:id]).lock_version }, status: :conflict
      end
  end
end
