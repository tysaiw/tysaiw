module Admin
  class SettingsController < BaseController
    permission :settings

    FIELDS = %i[name tagline seo_description social_image_id contact_email contact_phone contact_address company_name company_tax_id
      open closed_message instant_hold_minutes offline_hold_days original_offline_hold_days].freeze

    def show
      @setting = StoreSetting.current
    end

    def update
      @setting = StoreSetting.current
      @setting.assign_attributes(params.expect(store_setting: FIELDS))
      @setting.social_image_id = nil unless MediaAsset.exists?(id: @setting.social_image_id)
      changed = @setting.changed
      if @setting.save
        audit("settings.updated", @setting, "欄位" => changed.map { |field| StoreSetting.human_attribute_name(field) }.join("、")) if changed.any?
        redirect_to admin_settings_path, notice: "已儲存", status: :see_other
      else
        render :show, status: :unprocessable_content
      end
    end
  end
end
