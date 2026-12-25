class CreateStorefrontDesign < ActiveRecord::Migration[8.1]
  def change
    create_table :store_settings do |t|
      t.string :name, null: false, default: "我的商店"
      t.string :tagline, null: false, default: ""
      t.string :contact_email, null: false, default: ""
      t.string :contact_phone, null: false, default: ""
      t.string :contact_address, null: false, default: ""
      t.string :company_name, null: false, default: ""
      t.string :company_tax_id, null: false, default: ""
      t.string :seo_description, null: false, default: ""
      t.references :social_image, foreign_key: { to_table: :media_assets, on_delete: :nullify }
      t.boolean :open, null: false, default: true
      t.string :closed_message, null: false, default: "網站整理中，很快回來。"
      t.integer :instant_hold_minutes, null: false, default: 30
      t.integer :offline_hold_days, null: false, default: 3
      t.integer :original_offline_hold_days, null: false, default: 1
      t.string :ga4_measurement_id, null: false, default: ""
      t.string :meta_pixel_id, null: false, default: ""
      t.string :google_site_verification, null: false, default: ""
      t.timestamps
    end

    create_table :themes do |t|
      t.string :name, null: false
      t.boolean :live, null: false, default: false
      t.jsonb :draft, null: false, default: {}
      t.jsonb :published, null: false, default: {}
      t.datetime :published_at
      t.integer :lock_version, null: false, default: 0
      t.timestamps
      t.index :live, unique: true, where: "live"
    end

    create_table :theme_versions do |t|
      t.references :theme, null: false, foreign_key: { on_delete: :cascade }
      t.references :user, foreign_key: { on_delete: :nullify }
      t.jsonb :document, null: false
      t.string :note, null: false, default: ""
      t.datetime :created_at, null: false
    end

    create_table :menus do |t|
      t.string :handle, null: false, index: { unique: true }
      t.string :title, null: false
      t.jsonb :items, null: false, default: []
      t.timestamps
    end

    create_table :pages do |t|
      t.string :title, null: false
      t.string :slug, null: false, index: { unique: true }
      t.text :body, null: false, default: ""
      t.boolean :published, null: false, default: false
      t.string :seo_title, null: false, default: ""
      t.string :seo_description, null: false, default: ""
      t.timestamps
    end
  end
end
