# This file is auto-generated from the current state of the database. Instead
# of editing this file, please use the migrations feature of Active Record to
# incrementally modify your database, and then regenerate this schema definition.
#
# This file is the source Rails uses to define your schema when running `bin/rails
# db:schema:load`. When creating a new database, `bin/rails db:schema:load` tends to
# be faster and is potentially less error prone than running all of your
# migrations from scratch. Old migrations may fail to apply correctly if those
# migrations use external dependencies or application code.
#
# It's strongly recommended that you check this file into your version control system.

ActiveRecord::Schema[8.1].define(version: 2026_12_25_000007) do
  # These are extensions that must be enabled in order to support this database
  enable_extension "pg_catalog.plpgsql"

  create_table "active_storage_attachments", force: :cascade do |t|
    t.string "name", null: false
    t.string "record_type", null: false
    t.bigint "record_id", null: false
    t.bigint "blob_id", null: false
    t.datetime "created_at", null: false
    t.index ["blob_id"], name: "index_active_storage_attachments_on_blob_id"
    t.index ["record_type", "record_id", "name", "blob_id"], name: "index_active_storage_attachments_uniqueness", unique: true
  end

  create_table "active_storage_blobs", force: :cascade do |t|
    t.string "key", null: false
    t.string "filename", null: false
    t.string "content_type"
    t.text "metadata"
    t.string "service_name", null: false
    t.bigint "byte_size", null: false
    t.string "checksum"
    t.datetime "created_at", null: false
    t.index ["key"], name: "index_active_storage_blobs_on_key", unique: true
  end

  create_table "active_storage_variant_records", force: :cascade do |t|
    t.bigint "blob_id", null: false
    t.string "variation_digest", null: false
    t.index ["blob_id", "variation_digest"], name: "index_active_storage_variant_records_uniqueness", unique: true
  end

  create_table "admin_sessions", force: :cascade do |t|
    t.bigint "user_id", null: false
    t.string "token_digest", null: false
    t.string "ip_address"
    t.string "user_agent"
    t.datetime "last_seen_at", null: false
    t.datetime "expires_at", null: false
    t.datetime "elevated_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["token_digest"], name: "index_admin_sessions_on_token_digest", unique: true
    t.index ["user_id"], name: "index_admin_sessions_on_user_id"
  end

  create_table "audit_logs", force: :cascade do |t|
    t.bigint "user_id"
    t.string "actor_name", null: false
    t.string "action", null: false
    t.string "subject_type"
    t.bigint "subject_id"
    t.string "subject_label"
    t.jsonb "details", default: {}, null: false
    t.string "ip_address"
    t.datetime "created_at", null: false
    t.index ["created_at"], name: "index_audit_logs_on_created_at"
    t.index ["subject_type", "subject_id"], name: "index_audit_logs_on_subject_type_and_subject_id"
    t.index ["user_id"], name: "index_audit_logs_on_user_id"
  end

  create_table "cart_items", force: :cascade do |t|
    t.bigint "cart_id", null: false
    t.bigint "variant_id", null: false
    t.integer "quantity", default: 1, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["cart_id", "variant_id"], name: "index_cart_items_on_cart_id_and_variant_id", unique: true
    t.index ["cart_id"], name: "index_cart_items_on_cart_id"
    t.index ["variant_id"], name: "index_cart_items_on_variant_id"
    t.check_constraint "quantity > 0", name: "cart_items_quantity_positive"
  end

  create_table "carts", force: :cascade do |t|
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
  end

  create_table "collection_products", force: :cascade do |t|
    t.bigint "collection_id", null: false
    t.bigint "product_id", null: false
    t.integer "position", default: 0, null: false
    t.index ["collection_id", "product_id"], name: "index_collection_products_on_collection_id_and_product_id", unique: true
    t.index ["collection_id"], name: "index_collection_products_on_collection_id"
    t.index ["product_id"], name: "index_collection_products_on_product_id"
  end

  create_table "collections", force: :cascade do |t|
    t.string "title", null: false
    t.string "slug", null: false
    t.text "description", default: "", null: false
    t.bigint "media_asset_id"
    t.boolean "published", default: true, null: false
    t.integer "position", default: 0, null: false
    t.string "seo_title", default: "", null: false
    t.string "seo_description", default: "", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["media_asset_id"], name: "index_collections_on_media_asset_id"
    t.index ["slug"], name: "index_collections_on_slug", unique: true
  end

  create_table "inquiries", force: :cascade do |t|
    t.bigint "product_id"
    t.string "product_title", null: false
    t.text "name", null: false
    t.text "email", null: false
    t.text "phone"
    t.text "message", default: "", null: false
    t.string "status", default: "open", null: false
    t.text "internal_note", default: "", null: false
    t.string "client_ip"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["product_id"], name: "index_inquiries_on_product_id"
    t.index ["status", "created_at"], name: "index_inquiries_on_status_and_created_at"
    t.check_constraint "status::text = ANY (ARRAY['open'::character varying::text, 'quoted'::character varying::text, 'won'::character varying::text, 'closed'::character varying::text])", name: "inquiries_status_known"
  end

  create_table "integrations", force: :cascade do |t|
    t.string "code", null: false
    t.text "credentials"
    t.jsonb "config", default: {}, null: false
    t.boolean "enabled", default: false, null: false
    t.datetime "last_synced_at"
    t.string "last_error"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["code"], name: "index_integrations_on_code", unique: true
  end

  create_table "inventory_movements", force: :cascade do |t|
    t.bigint "variant_id", null: false
    t.bigint "order_id"
    t.bigint "user_id"
    t.string "kind", null: false
    t.integer "on_hand_delta", default: 0, null: false
    t.integer "reserved_delta", default: 0, null: false
    t.integer "on_hand_after", null: false
    t.integer "reserved_after", null: false
    t.string "note", default: "", null: false
    t.datetime "created_at", null: false
    t.index ["order_id"], name: "index_inventory_movements_on_order_id"
    t.index ["user_id"], name: "index_inventory_movements_on_user_id"
    t.index ["variant_id", "created_at"], name: "index_inventory_movements_on_variant_id_and_created_at"
    t.index ["variant_id"], name: "index_inventory_movements_on_variant_id"
  end

  create_table "media_assets", force: :cascade do |t|
    t.string "public_id", null: false
    t.string "filename", null: false
    t.string "alt", default: "", null: false
    t.integer "width", null: false
    t.integer "height", null: false
    t.integer "byte_size", null: false
    t.string "dominant_color", default: "#dddddd", null: false
    t.bigint "uploaded_by_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["public_id"], name: "index_media_assets_on_public_id", unique: true
    t.index ["uploaded_by_id"], name: "index_media_assets_on_uploaded_by_id"
  end

  create_table "menus", force: :cascade do |t|
    t.string "handle", null: false
    t.string "title", null: false
    t.jsonb "items", default: [], null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["handle"], name: "index_menus_on_handle", unique: true
  end

  create_table "metric_days", force: :cascade do |t|
    t.string "source", null: false
    t.date "date", null: false
    t.jsonb "data", default: {}, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["source", "date"], name: "index_metric_days_on_source_and_date", unique: true
  end

  create_table "metric_snapshots", force: :cascade do |t|
    t.string "source", null: false
    t.string "kind", null: false
    t.integer "days", null: false
    t.jsonb "rows", default: [], null: false
    t.datetime "fetched_at", null: false
    t.index ["source", "kind", "days"], name: "index_metric_snapshots_on_source_and_kind_and_days", unique: true
  end

  create_table "order_events", force: :cascade do |t|
    t.bigint "order_id", null: false
    t.bigint "user_id"
    t.string "kind", null: false
    t.string "message", null: false
    t.datetime "created_at", null: false
    t.index ["order_id"], name: "index_order_events_on_order_id"
    t.index ["user_id"], name: "index_order_events_on_user_id"
  end

  create_table "order_items", force: :cascade do |t|
    t.bigint "order_id", null: false
    t.bigint "product_id"
    t.bigint "variant_id"
    t.bigint "media_asset_id"
    t.string "kind", null: false
    t.string "title", null: false
    t.string "variant_title", default: "", null: false
    t.string "sku"
    t.integer "unit_price", null: false
    t.integer "quantity", null: false
    t.string "stock_state", default: "none", null: false
    t.index ["media_asset_id"], name: "index_order_items_on_media_asset_id"
    t.index ["order_id"], name: "index_order_items_on_order_id"
    t.index ["product_id"], name: "index_order_items_on_product_id"
    t.index ["variant_id"], name: "index_order_items_on_variant_id"
    t.check_constraint "quantity > 0", name: "order_items_quantity_positive"
    t.check_constraint "stock_state::text = ANY (ARRAY['none'::character varying::text, 'reserved'::character varying::text, 'sold'::character varying::text, 'released'::character varying::text])", name: "order_items_stock_state_known"
    t.check_constraint "unit_price >= 0", name: "order_items_price_not_negative"
  end

  create_table "orders", force: :cascade do |t|
    t.string "number", null: false
    t.string "access_token", null: false
    t.text "email", null: false
    t.text "phone", null: false
    t.text "customer_name", null: false
    t.string "postal_code"
    t.string "city"
    t.string "district"
    t.text "address_line"
    t.text "customer_note"
    t.text "internal_note"
    t.bigint "shipping_method_id"
    t.string "shipping_method_name", null: false
    t.integer "subtotal", null: false
    t.integer "shipping_fee", default: 0, null: false
    t.integer "total", null: false
    t.integer "refunded_total", default: 0, null: false
    t.string "payment_status", default: "pending", null: false
    t.string "fulfillment_status", default: "unfulfilled", null: false
    t.datetime "reserved_until"
    t.datetime "paid_at"
    t.datetime "shipped_at"
    t.datetime "delivered_at"
    t.datetime "cancelled_at"
    t.string "cancel_reason"
    t.string "tracking_carrier"
    t.string "tracking_number"
    t.string "invoice_type", default: "personal", null: false
    t.text "invoice_carrier"
    t.string "invoice_tax_id"
    t.string "invoice_title"
    t.string "invoice_love_code"
    t.string "invoice_number"
    t.boolean "test", default: false, null: false
    t.string "attention_reason"
    t.jsonb "attribution", default: {}, null: false
    t.string "client_ip"
    t.string "user_agent"
    t.bigint "quote_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["access_token"], name: "index_orders_on_access_token", unique: true
    t.index ["created_at"], name: "index_orders_on_created_at"
    t.index ["email"], name: "index_orders_on_email"
    t.index ["number"], name: "index_orders_on_number", unique: true
    t.index ["paid_at"], name: "index_orders_on_paid_at"
    t.index ["payment_status", "fulfillment_status"], name: "index_orders_on_payment_status_and_fulfillment_status"
    t.index ["phone"], name: "index_orders_on_phone"
    t.index ["quote_id"], name: "index_orders_on_quote_id"
    t.index ["reserved_until"], name: "index_orders_on_reserved_until", where: "(((payment_status)::text = 'pending'::text) AND (cancelled_at IS NULL))"
    t.index ["shipping_method_id"], name: "index_orders_on_shipping_method_id"
    t.check_constraint "fulfillment_status::text = ANY (ARRAY['unfulfilled'::character varying::text, 'shipped'::character varying::text, 'delivered'::character varying::text])", name: "orders_fulfillment_status_known"
    t.check_constraint "payment_status::text = ANY (ARRAY['pending'::character varying::text, 'paid'::character varying::text, 'partially_refunded'::character varying::text, 'refunded'::character varying::text])", name: "orders_payment_status_known"
    t.check_constraint "refunded_total >= 0 AND refunded_total <= total", name: "orders_refund_within_total"
    t.check_constraint "total = (subtotal + shipping_fee)", name: "orders_total_adds_up"
    t.check_constraint "total >= 0 AND subtotal >= 0 AND shipping_fee >= 0", name: "orders_amounts_not_negative"
  end

  create_table "pages", force: :cascade do |t|
    t.string "title", null: false
    t.string "slug", null: false
    t.text "body", default: "", null: false
    t.boolean "published", default: false, null: false
    t.string "seo_title", default: "", null: false
    t.string "seo_description", default: "", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["slug"], name: "index_pages_on_slug", unique: true
  end

  create_table "payment_events", force: :cascade do |t|
    t.bigint "payment_id"
    t.string "provider", null: false
    t.string "kind", null: false
    t.boolean "verified"
    t.string "outcome", default: "", null: false
    t.jsonb "payload", default: {}, null: false
    t.string "ip_address"
    t.datetime "created_at", null: false
    t.index ["payment_id"], name: "index_payment_events_on_payment_id"
    t.index ["provider", "created_at"], name: "index_payment_events_on_provider_and_created_at"
  end

  create_table "payment_providers", force: :cascade do |t|
    t.string "code", null: false
    t.boolean "enabled", default: false, null: false
    t.boolean "test_mode", default: true, null: false
    t.text "credentials"
    t.string "enabled_methods", default: [], null: false, array: true
    t.integer "position", default: 0, null: false
    t.datetime "last_checked_at"
    t.boolean "last_check_ok"
    t.string "last_check_message"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["code"], name: "index_payment_providers_on_code", unique: true
  end

  create_table "payments", force: :cascade do |t|
    t.bigint "order_id", null: false
    t.string "provider", null: false
    t.string "payment_method", null: false
    t.string "status", default: "pending", null: false
    t.string "merchant_trade_no", null: false
    t.string "provider_trade_no"
    t.integer "amount", null: false
    t.integer "refunded_amount", default: 0, null: false
    t.boolean "test_mode", default: false, null: false
    t.boolean "simulated", default: false, null: false
    t.string "bank_code"
    t.text "virtual_account"
    t.text "store_code"
    t.datetime "pay_before"
    t.string "card_last4"
    t.string "auth_code"
    t.string "channel"
    t.string "failure_code"
    t.string "failure_message"
    t.datetime "paid_at"
    t.datetime "last_queried_at"
    t.jsonb "data", default: {}, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["order_id"], name: "index_payments_on_order_id"
    t.index ["provider", "merchant_trade_no"], name: "index_payments_on_provider_and_merchant_trade_no", unique: true
    t.index ["provider", "provider_trade_no"], name: "index_payments_on_provider_and_provider_trade_no"
    t.index ["status", "created_at"], name: "index_payments_on_status_and_created_at"
    t.check_constraint "amount > 0", name: "payments_amount_positive"
    t.check_constraint "refunded_amount >= 0 AND refunded_amount <= amount", name: "payments_refund_within_amount"
    t.check_constraint "status::text = ANY (ARRAY['pending'::character varying::text, 'awaiting'::character varying::text, 'paid'::character varying::text, 'failed'::character varying::text, 'expired'::character varying::text])", name: "payments_status_known"
  end

  create_table "product_images", force: :cascade do |t|
    t.bigint "product_id", null: false
    t.bigint "media_asset_id", null: false
    t.integer "position", default: 0, null: false
    t.index ["media_asset_id"], name: "index_product_images_on_media_asset_id"
    t.index ["product_id", "media_asset_id"], name: "index_product_images_on_product_id_and_media_asset_id", unique: true
    t.index ["product_id"], name: "index_product_images_on_product_id"
  end

  create_table "products", force: :cascade do |t|
    t.string "kind", default: "standard", null: false
    t.string "title", null: false
    t.string "subtitle", default: "", null: false
    t.string "slug", null: false
    t.text "description", default: "", null: false
    t.string "status", default: "draft", null: false
    t.datetime "publish_at"
    t.datetime "unpublish_at"
    t.boolean "price_on_request", default: false, null: false
    t.string "option_names", default: [], null: false, array: true
    t.string "shipping_class", default: "standard", null: false
    t.string "seo_title", default: "", null: false
    t.string "seo_description", default: "", null: false
    t.string "artist_name", default: "", null: false
    t.string "artwork_year", default: "", null: false
    t.string "medium", default: "", null: false
    t.decimal "height_cm", precision: 7, scale: 1
    t.decimal "width_cm", precision: 7, scale: 1
    t.decimal "depth_cm", precision: 7, scale: 1
    t.string "framing", default: "", null: false
    t.string "signature_note", default: "", null: false
    t.boolean "certificate", default: false, null: false
    t.bigint "original_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["kind"], name: "index_products_on_kind"
    t.index ["original_id"], name: "index_products_on_original_id"
    t.index ["slug"], name: "index_products_on_slug", unique: true
    t.index ["status", "publish_at", "unpublish_at"], name: "index_products_on_status_and_publish_at_and_unpublish_at"
    t.check_constraint "kind::text = ANY (ARRAY['standard'::character varying::text, 'original'::character varying::text, 'print'::character varying::text])", name: "products_kind_known"
    t.check_constraint "shipping_class::text = ANY (ARRAY['standard'::character varying::text, 'art'::character varying::text])", name: "products_shipping_class_known"
    t.check_constraint "status::text = ANY (ARRAY['draft'::character varying::text, 'active'::character varying::text, 'archived'::character varying::text])", name: "products_status_known"
  end

  create_table "quotes", force: :cascade do |t|
    t.bigint "inquiry_id"
    t.bigint "variant_id", null: false
    t.bigint "created_by_id"
    t.string "token", null: false
    t.integer "price", null: false
    t.integer "shipping_fee", default: 0, null: false
    t.string "message", default: "", null: false
    t.datetime "expires_at", null: false
    t.datetime "revoked_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["created_by_id"], name: "index_quotes_on_created_by_id"
    t.index ["inquiry_id"], name: "index_quotes_on_inquiry_id"
    t.index ["token"], name: "index_quotes_on_token", unique: true
    t.index ["variant_id"], name: "index_quotes_on_variant_id"
    t.check_constraint "price > 0", name: "quotes_price_positive"
    t.check_constraint "shipping_fee >= 0", name: "quotes_shipping_fee_not_negative"
  end

  create_table "refunds", force: :cascade do |t|
    t.bigint "order_id", null: false
    t.bigint "payment_id", null: false
    t.bigint "user_id"
    t.integer "amount", null: false
    t.string "status", default: "pending", null: false
    t.string "reason", default: "", null: false
    t.boolean "restock", default: false, null: false
    t.boolean "manual", default: false, null: false
    t.string "provider_ref"
    t.string "failure_message"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["order_id"], name: "index_refunds_on_order_id"
    t.index ["payment_id"], name: "index_refunds_on_payment_id"
    t.index ["user_id"], name: "index_refunds_on_user_id"
    t.check_constraint "amount > 0", name: "refunds_amount_positive"
    t.check_constraint "status::text = ANY (ARRAY['pending'::character varying::text, 'succeeded'::character varying::text, 'failed'::character varying::text, 'unknown'::character varying::text])", name: "refunds_status_known"
  end

  create_table "shipping_methods", force: :cascade do |t|
    t.string "name", null: false
    t.string "description", default: "", null: false
    t.integer "fee", default: 0, null: false
    t.integer "free_over"
    t.boolean "handles_art", default: false, null: false
    t.boolean "requires_address", default: true, null: false
    t.boolean "active", default: true, null: false
    t.integer "position", default: 0, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.check_constraint "fee >= 0", name: "shipping_methods_fee_not_negative"
  end

  create_table "solid_cache_entries", force: :cascade do |t|
    t.binary "key", null: false
    t.binary "value", null: false
    t.datetime "created_at", null: false
    t.bigint "key_hash", null: false
    t.integer "byte_size", null: false
    t.index ["byte_size"], name: "index_solid_cache_entries_on_byte_size"
    t.index ["key_hash", "byte_size"], name: "index_solid_cache_entries_on_key_hash_and_byte_size"
    t.index ["key_hash"], name: "index_solid_cache_entries_on_key_hash", unique: true
  end

  create_table "solid_queue_batch_executions", force: :cascade do |t|
    t.bigint "job_id", null: false
    t.bigint "batch_id", null: false
    t.datetime "created_at", null: false
    t.index ["batch_id"], name: "index_solid_queue_batch_executions_on_batch_id"
    t.index ["job_id"], name: "index_solid_queue_batch_executions_on_job_id", unique: true
  end

  create_table "solid_queue_batches", force: :cascade do |t|
    t.string "active_job_batch_id"
    t.string "description"
    t.text "on_finish"
    t.text "on_success"
    t.text "on_failure"
    t.text "metadata"
    t.integer "total_jobs", default: 0, null: false
    t.integer "completed_jobs", default: 0, null: false
    t.integer "failed_jobs", default: 0, null: false
    t.datetime "enqueued_at"
    t.datetime "finished_at"
    t.datetime "failed_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["active_job_batch_id"], name: "index_solid_queue_batches_on_active_job_batch_id", unique: true
    t.index ["finished_at"], name: "index_solid_queue_batches_on_finished_at"
  end

  create_table "solid_queue_blocked_executions", force: :cascade do |t|
    t.bigint "job_id", null: false
    t.string "queue_name", null: false
    t.integer "priority", default: 0, null: false
    t.string "concurrency_key", null: false
    t.datetime "expires_at", null: false
    t.datetime "created_at", null: false
    t.index ["concurrency_key", "priority", "job_id"], name: "index_solid_queue_blocked_executions_for_release"
    t.index ["expires_at", "concurrency_key"], name: "index_solid_queue_blocked_executions_for_maintenance"
    t.index ["job_id"], name: "index_solid_queue_blocked_executions_on_job_id", unique: true
  end

  create_table "solid_queue_claimed_executions", force: :cascade do |t|
    t.bigint "job_id", null: false
    t.bigint "process_id"
    t.datetime "created_at", null: false
    t.index ["job_id"], name: "index_solid_queue_claimed_executions_on_job_id", unique: true
    t.index ["process_id", "job_id"], name: "index_solid_queue_claimed_executions_on_process_id_and_job_id"
  end

  create_table "solid_queue_failed_executions", force: :cascade do |t|
    t.bigint "job_id", null: false
    t.text "error"
    t.datetime "created_at", null: false
    t.index ["job_id"], name: "index_solid_queue_failed_executions_on_job_id", unique: true
  end

  create_table "solid_queue_jobs", force: :cascade do |t|
    t.string "queue_name", null: false
    t.string "class_name", null: false
    t.text "arguments"
    t.integer "priority", default: 0, null: false
    t.string "active_job_id"
    t.datetime "scheduled_at"
    t.datetime "finished_at"
    t.string "concurrency_key"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.bigint "batch_id"
    t.index ["active_job_id"], name: "index_solid_queue_jobs_on_active_job_id"
    t.index ["batch_id"], name: "index_solid_queue_jobs_on_batch_id"
    t.index ["class_name"], name: "index_solid_queue_jobs_on_class_name"
    t.index ["finished_at"], name: "index_solid_queue_jobs_on_finished_at"
    t.index ["queue_name", "finished_at"], name: "index_solid_queue_jobs_for_filtering"
    t.index ["scheduled_at", "finished_at"], name: "index_solid_queue_jobs_for_alerting"
  end

  create_table "solid_queue_pauses", force: :cascade do |t|
    t.string "queue_name", null: false
    t.datetime "created_at", null: false
    t.index ["queue_name"], name: "index_solid_queue_pauses_on_queue_name", unique: true
  end

  create_table "solid_queue_processes", force: :cascade do |t|
    t.string "kind", null: false
    t.datetime "last_heartbeat_at", null: false
    t.bigint "supervisor_id"
    t.integer "pid", null: false
    t.string "hostname"
    t.text "metadata"
    t.datetime "created_at", null: false
    t.string "name", null: false
    t.index ["last_heartbeat_at"], name: "index_solid_queue_processes_on_last_heartbeat_at"
    t.index ["name", "supervisor_id"], name: "index_solid_queue_processes_on_name_and_supervisor_id", unique: true
    t.index ["supervisor_id"], name: "index_solid_queue_processes_on_supervisor_id"
  end

  create_table "solid_queue_ready_executions", force: :cascade do |t|
    t.bigint "job_id", null: false
    t.string "queue_name", null: false
    t.integer "priority", default: 0, null: false
    t.datetime "created_at", null: false
    t.index ["job_id"], name: "index_solid_queue_ready_executions_on_job_id", unique: true
    t.index ["priority", "job_id"], name: "index_solid_queue_poll_all"
    t.index ["queue_name", "priority", "job_id"], name: "index_solid_queue_poll_by_queue"
  end

  create_table "solid_queue_recurring_executions", force: :cascade do |t|
    t.bigint "job_id", null: false
    t.string "task_key", null: false
    t.datetime "run_at", null: false
    t.datetime "created_at", null: false
    t.index ["job_id"], name: "index_solid_queue_recurring_executions_on_job_id", unique: true
    t.index ["task_key", "run_at"], name: "index_solid_queue_recurring_executions_on_task_key_and_run_at", unique: true
  end

  create_table "solid_queue_recurring_tasks", force: :cascade do |t|
    t.string "key", null: false
    t.string "schedule", null: false
    t.string "command", limit: 2048
    t.string "class_name"
    t.text "arguments"
    t.string "queue_name"
    t.integer "priority", default: 0
    t.boolean "static", default: true, null: false
    t.text "description"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["key"], name: "index_solid_queue_recurring_tasks_on_key", unique: true
    t.index ["static"], name: "index_solid_queue_recurring_tasks_on_static"
  end

  create_table "solid_queue_scheduled_executions", force: :cascade do |t|
    t.bigint "job_id", null: false
    t.string "queue_name", null: false
    t.integer "priority", default: 0, null: false
    t.datetime "scheduled_at", null: false
    t.datetime "created_at", null: false
    t.index ["job_id"], name: "index_solid_queue_scheduled_executions_on_job_id", unique: true
    t.index ["scheduled_at", "priority", "job_id"], name: "index_solid_queue_dispatch_all"
  end

  create_table "solid_queue_semaphores", force: :cascade do |t|
    t.string "key", null: false
    t.integer "value", default: 1, null: false
    t.datetime "expires_at", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["expires_at"], name: "index_solid_queue_semaphores_on_expires_at"
    t.index ["key", "value"], name: "index_solid_queue_semaphores_on_key_and_value"
    t.index ["key"], name: "index_solid_queue_semaphores_on_key", unique: true
  end

  create_table "store_settings", force: :cascade do |t|
    t.string "name", default: "我的商店", null: false
    t.string "tagline", default: "", null: false
    t.string "contact_email", default: "", null: false
    t.string "contact_phone", default: "", null: false
    t.string "contact_address", default: "", null: false
    t.string "company_name", default: "", null: false
    t.string "company_tax_id", default: "", null: false
    t.string "seo_description", default: "", null: false
    t.bigint "social_image_id"
    t.boolean "open", default: true, null: false
    t.string "closed_message", default: "網站整理中，很快回來。", null: false
    t.integer "instant_hold_minutes", default: 30, null: false
    t.integer "offline_hold_days", default: 3, null: false
    t.integer "original_offline_hold_days", default: 1, null: false
    t.string "ga4_measurement_id", default: "", null: false
    t.string "meta_pixel_id", default: "", null: false
    t.string "google_site_verification", default: "", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["social_image_id"], name: "index_store_settings_on_social_image_id"
  end

  create_table "theme_versions", force: :cascade do |t|
    t.bigint "theme_id", null: false
    t.bigint "user_id"
    t.jsonb "document", null: false
    t.string "note", default: "", null: false
    t.datetime "created_at", null: false
    t.index ["theme_id"], name: "index_theme_versions_on_theme_id"
    t.index ["user_id"], name: "index_theme_versions_on_user_id"
  end

  create_table "themes", force: :cascade do |t|
    t.string "name", null: false
    t.boolean "live", default: false, null: false
    t.jsonb "draft", default: {}, null: false
    t.jsonb "published", default: {}, null: false
    t.datetime "published_at"
    t.integer "lock_version", default: 0, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["live"], name: "index_themes_on_live", unique: true, where: "live"
  end

  create_table "users", force: :cascade do |t|
    t.string "name", null: false
    t.string "email_address", null: false
    t.string "password_digest", null: false
    t.string "role", default: "editor", null: false
    t.boolean "active", default: true, null: false
    t.text "otp_secret"
    t.datetime "otp_enabled_at"
    t.bigint "otp_last_step"
    t.text "recovery_code_digests"
    t.integer "failed_sign_ins", default: 0, null: false
    t.datetime "locked_until"
    t.datetime "last_sign_in_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index "lower((email_address)::text)", name: "index_users_on_lower_email", unique: true
    t.check_constraint "role::text = ANY (ARRAY['owner'::character varying::text, 'manager'::character varying::text, 'editor'::character varying::text])", name: "users_role_known"
  end

  create_table "variants", force: :cascade do |t|
    t.bigint "product_id", null: false
    t.string "sku"
    t.string "option1"
    t.string "option2"
    t.string "option3"
    t.integer "price", default: 0, null: false
    t.integer "compare_at_price"
    t.boolean "track_inventory", default: true, null: false
    t.integer "on_hand", default: 0, null: false
    t.integer "reserved", default: 0, null: false
    t.integer "low_stock_threshold", default: 3, null: false
    t.decimal "width_cm", precision: 7, scale: 1
    t.decimal "height_cm", precision: 7, scale: 1
    t.bigint "media_asset_id"
    t.integer "position", default: 0, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index "product_id, COALESCE(option1, ''::character varying), COALESCE(option2, ''::character varying), COALESCE(option3, ''::character varying)", name: "index_variants_on_options", unique: true
    t.index ["media_asset_id"], name: "index_variants_on_media_asset_id"
    t.index ["product_id"], name: "index_variants_on_product_id"
    t.index ["sku"], name: "index_variants_on_sku", unique: true, where: "((sku IS NOT NULL) AND ((sku)::text <> ''::text))"
    t.check_constraint "on_hand >= 0", name: "variants_on_hand_not_negative"
    t.check_constraint "price >= 0", name: "variants_price_not_negative"
    t.check_constraint "reserved >= 0 AND reserved <= on_hand", name: "variants_reserved_within_on_hand"
  end

  add_foreign_key "active_storage_attachments", "active_storage_blobs", column: "blob_id"
  add_foreign_key "active_storage_variant_records", "active_storage_blobs", column: "blob_id"
  add_foreign_key "admin_sessions", "users", on_delete: :cascade
  add_foreign_key "audit_logs", "users", on_delete: :nullify
  add_foreign_key "cart_items", "carts", on_delete: :cascade
  add_foreign_key "cart_items", "variants", on_delete: :cascade
  add_foreign_key "collection_products", "collections", on_delete: :cascade
  add_foreign_key "collection_products", "products", on_delete: :cascade
  add_foreign_key "collections", "media_assets", on_delete: :nullify
  add_foreign_key "inquiries", "products", on_delete: :nullify
  add_foreign_key "inventory_movements", "orders", on_delete: :nullify
  add_foreign_key "inventory_movements", "users", on_delete: :nullify
  add_foreign_key "inventory_movements", "variants", on_delete: :cascade
  add_foreign_key "media_assets", "users", column: "uploaded_by_id", on_delete: :nullify
  add_foreign_key "order_events", "orders", on_delete: :cascade
  add_foreign_key "order_events", "users", on_delete: :nullify
  add_foreign_key "order_items", "media_assets", on_delete: :nullify
  add_foreign_key "order_items", "orders", on_delete: :cascade
  add_foreign_key "order_items", "products", on_delete: :nullify
  add_foreign_key "order_items", "variants", on_delete: :nullify
  add_foreign_key "orders", "quotes", on_delete: :nullify
  add_foreign_key "orders", "shipping_methods", on_delete: :nullify
  add_foreign_key "payment_events", "payments", on_delete: :nullify
  add_foreign_key "payments", "orders"
  add_foreign_key "product_images", "media_assets", on_delete: :cascade
  add_foreign_key "product_images", "products", on_delete: :cascade
  add_foreign_key "products", "products", column: "original_id", on_delete: :nullify
  add_foreign_key "quotes", "inquiries", on_delete: :nullify
  add_foreign_key "quotes", "users", column: "created_by_id", on_delete: :nullify
  add_foreign_key "quotes", "variants", on_delete: :cascade
  add_foreign_key "refunds", "orders"
  add_foreign_key "refunds", "payments"
  add_foreign_key "refunds", "users", on_delete: :nullify
  add_foreign_key "solid_queue_batch_executions", "solid_queue_batches", column: "batch_id", on_delete: :cascade
  add_foreign_key "solid_queue_batch_executions", "solid_queue_jobs", column: "job_id", on_delete: :cascade
  add_foreign_key "solid_queue_blocked_executions", "solid_queue_jobs", column: "job_id", on_delete: :cascade
  add_foreign_key "solid_queue_claimed_executions", "solid_queue_jobs", column: "job_id", on_delete: :cascade
  add_foreign_key "solid_queue_failed_executions", "solid_queue_jobs", column: "job_id", on_delete: :cascade
  add_foreign_key "solid_queue_ready_executions", "solid_queue_jobs", column: "job_id", on_delete: :cascade
  add_foreign_key "solid_queue_recurring_executions", "solid_queue_jobs", column: "job_id", on_delete: :cascade
  add_foreign_key "solid_queue_scheduled_executions", "solid_queue_jobs", column: "job_id", on_delete: :cascade
  add_foreign_key "store_settings", "media_assets", column: "social_image_id", on_delete: :nullify
  add_foreign_key "theme_versions", "themes", on_delete: :cascade
  add_foreign_key "theme_versions", "users", on_delete: :nullify
  add_foreign_key "variants", "media_assets", on_delete: :nullify
  add_foreign_key "variants", "products", on_delete: :cascade
end
