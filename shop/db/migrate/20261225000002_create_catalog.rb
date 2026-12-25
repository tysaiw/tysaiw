class CreateCatalog < ActiveRecord::Migration[8.1]
  def change
    create_active_storage_tables

    create_table :media_assets do |t|
      t.string :public_id, null: false, index: { unique: true }
      t.string :filename, null: false
      t.string :alt, null: false, default: ""
      t.integer :width, null: false
      t.integer :height, null: false
      t.integer :byte_size, null: false
      t.string :dominant_color, null: false, default: "#dddddd"
      t.references :uploaded_by, foreign_key: { to_table: :users, on_delete: :nullify }
      t.timestamps
    end

    create_table :products do |t|
      t.string :kind, null: false, default: "standard"
      t.string :title, null: false
      t.string :subtitle, null: false, default: ""
      t.string :slug, null: false, index: { unique: true }
      t.text :description, null: false, default: ""
      t.string :status, null: false, default: "draft"
      t.datetime :publish_at
      t.datetime :unpublish_at
      t.boolean :price_on_request, null: false, default: false
      t.string :option_names, array: true, null: false, default: []
      t.string :shipping_class, null: false, default: "standard"
      t.string :seo_title, null: false, default: ""
      t.string :seo_description, null: false, default: ""

      # 作品資訊（原作與複製畫）
      t.string :artist_name, null: false, default: ""
      t.string :artwork_year, null: false, default: ""
      t.string :medium, null: false, default: ""
      t.decimal :height_cm, precision: 7, scale: 1
      t.decimal :width_cm, precision: 7, scale: 1
      t.decimal :depth_cm, precision: 7, scale: 1
      t.string :framing, null: false, default: ""
      t.string :signature_note, null: false, default: ""
      t.boolean :certificate, null: false, default: false
      t.references :original, foreign_key: { to_table: :products, on_delete: :nullify }

      t.timestamps

      t.index [ :status, :publish_at, :unpublish_at ]
      t.index :kind
      t.check_constraint "kind IN ('standard', 'original', 'print')", name: "products_kind_known"
      t.check_constraint "status IN ('draft', 'active', 'archived')", name: "products_status_known"
      t.check_constraint "shipping_class IN ('standard', 'art')", name: "products_shipping_class_known"
    end

    create_table :product_images do |t|
      t.references :product, null: false, foreign_key: { on_delete: :cascade }
      t.references :media_asset, null: false, foreign_key: { on_delete: :cascade }
      t.integer :position, null: false, default: 0
      t.index [ :product_id, :media_asset_id ], unique: true
    end

    create_table :variants do |t|
      t.references :product, null: false, foreign_key: { on_delete: :cascade }
      t.string :sku
      t.string :option1
      t.string :option2
      t.string :option3
      t.integer :price, null: false, default: 0
      t.integer :compare_at_price
      t.boolean :track_inventory, null: false, default: true
      t.integer :on_hand, null: false, default: 0
      t.integer :reserved, null: false, default: 0
      t.integer :low_stock_threshold, null: false, default: 3
      t.decimal :width_cm, precision: 7, scale: 1
      t.decimal :height_cm, precision: 7, scale: 1
      t.references :media_asset, foreign_key: { on_delete: :nullify }
      t.integer :position, null: false, default: 0
      t.timestamps

      t.index :sku, unique: true, where: "sku IS NOT NULL AND sku <> ''"
      t.index "product_id, COALESCE(option1, ''), COALESCE(option2, ''), COALESCE(option3, '')", unique: true, name: "index_variants_on_options"

      # 防超賣的最後一道：就算程式有錯，資料庫也不會讓保留量超過實際庫存
      t.check_constraint "price >= 0", name: "variants_price_not_negative"
      t.check_constraint "on_hand >= 0", name: "variants_on_hand_not_negative"
      t.check_constraint "reserved >= 0 AND reserved <= on_hand", name: "variants_reserved_within_on_hand"
    end

    create_table :collections do |t|
      t.string :title, null: false
      t.string :slug, null: false, index: { unique: true }
      t.text :description, null: false, default: ""
      t.references :media_asset, foreign_key: { on_delete: :nullify }
      t.boolean :published, null: false, default: true
      t.integer :position, null: false, default: 0
      t.string :seo_title, null: false, default: ""
      t.string :seo_description, null: false, default: ""
      t.timestamps
    end

    create_table :collection_products do |t|
      t.references :collection, null: false, foreign_key: { on_delete: :cascade }
      t.references :product, null: false, foreign_key: { on_delete: :cascade }
      t.integer :position, null: false, default: 0
      t.index [ :collection_id, :product_id ], unique: true
    end
  end

  private
    def create_active_storage_tables
      create_table :active_storage_blobs do |t|
        t.string   :key,          null: false
        t.string   :filename,     null: false
        t.string   :content_type
        t.text     :metadata
        t.string   :service_name, null: false
        t.bigint   :byte_size,    null: false
        t.string   :checksum
        t.datetime :created_at, precision: 6, null: false
        t.index [ :key ], unique: true
      end

      create_table :active_storage_attachments do |t|
        t.string     :name,     null: false
        t.references :record,   null: false, polymorphic: true, index: false
        t.references :blob,     null: false
        t.datetime :created_at, precision: 6, null: false
        t.index [ :record_type, :record_id, :name, :blob_id ], name: :index_active_storage_attachments_uniqueness, unique: true
        t.foreign_key :active_storage_blobs, column: :blob_id
      end

      create_table :active_storage_variant_records do |t|
        t.belongs_to :blob, null: false, index: false
        t.string :variation_digest, null: false
        t.index [ :blob_id, :variation_digest ], name: :index_active_storage_variant_records_uniqueness, unique: true
        t.foreign_key :active_storage_blobs, column: :blob_id
      end
    end
end
