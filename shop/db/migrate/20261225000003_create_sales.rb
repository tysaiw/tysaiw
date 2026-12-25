class CreateSales < ActiveRecord::Migration[8.1]
  def change
    create_table :shipping_methods do |t|
      t.string :name, null: false
      t.string :description, null: false, default: ""
      t.integer :fee, null: false, default: 0
      t.integer :free_over
      t.boolean :handles_art, null: false, default: false
      t.boolean :requires_address, null: false, default: true
      t.boolean :active, null: false, default: true
      t.integer :position, null: false, default: 0
      t.timestamps
      t.check_constraint "fee >= 0", name: "shipping_methods_fee_not_negative"
    end

    create_table :carts do |t|
      t.timestamps
    end

    create_table :cart_items do |t|
      t.references :cart, null: false, foreign_key: { on_delete: :cascade }
      t.references :variant, null: false, foreign_key: { on_delete: :cascade }
      t.integer :quantity, null: false, default: 1
      t.timestamps
      t.index [ :cart_id, :variant_id ], unique: true
      t.check_constraint "quantity > 0", name: "cart_items_quantity_positive"
    end

    create_table :inquiries do |t|
      t.references :product, foreign_key: { on_delete: :nullify }
      t.string :product_title, null: false
      t.text :name, null: false
      t.text :email, null: false
      t.text :phone
      t.text :message, null: false, default: ""
      t.string :status, null: false, default: "open"
      t.text :internal_note, null: false, default: ""
      t.string :client_ip
      t.timestamps
      t.index [ :status, :created_at ]
      t.check_constraint "status IN ('open', 'quoted', 'won', 'closed')", name: "inquiries_status_known"
    end

    create_table :quotes do |t|
      t.references :inquiry, foreign_key: { on_delete: :nullify }
      t.references :variant, null: false, foreign_key: { on_delete: :cascade }
      t.references :created_by, foreign_key: { to_table: :users, on_delete: :nullify }
      t.string :token, null: false, index: { unique: true }
      t.integer :price, null: false
      t.integer :shipping_fee, null: false, default: 0
      t.string :message, null: false, default: ""
      t.datetime :expires_at, null: false
      t.datetime :revoked_at
      t.timestamps
      t.check_constraint "price > 0", name: "quotes_price_positive"
      t.check_constraint "shipping_fee >= 0", name: "quotes_shipping_fee_not_negative"
    end

    create_table :orders do |t|
      t.string :number, null: false, index: { unique: true }
      t.string :access_token, null: false, index: { unique: true }

      # 個資欄位以 Active Record 加密存放；email 與 phone 用可查詢的加密，後台才能搜尋
      t.text :email, null: false
      t.text :phone, null: false
      t.text :customer_name, null: false
      t.string :postal_code
      t.string :city
      t.string :district
      t.text :address_line
      t.text :customer_note
      t.text :internal_note

      t.references :shipping_method, foreign_key: { on_delete: :nullify }
      t.string :shipping_method_name, null: false
      t.integer :subtotal, null: false
      t.integer :shipping_fee, null: false, default: 0
      t.integer :total, null: false
      t.integer :refunded_total, null: false, default: 0

      t.string :payment_status, null: false, default: "pending"
      t.string :fulfillment_status, null: false, default: "unfulfilled"
      t.datetime :reserved_until
      t.datetime :paid_at
      t.datetime :shipped_at
      t.datetime :delivered_at
      t.datetime :cancelled_at
      t.string :cancel_reason
      t.string :tracking_carrier
      t.string :tracking_number

      t.string :invoice_type, null: false, default: "personal"
      t.text :invoice_carrier
      t.string :invoice_tax_id
      t.string :invoice_title
      t.string :invoice_love_code
      t.string :invoice_number

      t.boolean :test, null: false, default: false
      t.string :attention_reason
      t.jsonb :attribution, null: false, default: {}
      t.string :client_ip
      t.string :user_agent
      t.references :quote, foreign_key: { on_delete: :nullify }
      t.timestamps

      t.index :email
      t.index :phone
      t.index :created_at
      t.index :paid_at
      t.index [ :payment_status, :fulfillment_status ]
      t.index :reserved_until, where: "payment_status = 'pending' AND cancelled_at IS NULL"
      t.check_constraint "total >= 0 AND subtotal >= 0 AND shipping_fee >= 0", name: "orders_amounts_not_negative"
      t.check_constraint "total = subtotal + shipping_fee", name: "orders_total_adds_up"
      t.check_constraint "refunded_total >= 0 AND refunded_total <= total", name: "orders_refund_within_total"
      t.check_constraint "payment_status IN ('pending', 'paid', 'partially_refunded', 'refunded')", name: "orders_payment_status_known"
      t.check_constraint "fulfillment_status IN ('unfulfilled', 'shipped', 'delivered')", name: "orders_fulfillment_status_known"
    end

    create_table :order_items do |t|
      t.references :order, null: false, foreign_key: { on_delete: :cascade }
      t.references :product, foreign_key: { on_delete: :nullify }
      t.references :variant, foreign_key: { on_delete: :nullify }
      t.references :media_asset, foreign_key: { on_delete: :nullify }
      t.string :kind, null: false
      t.string :title, null: false
      t.string :variant_title, null: false, default: ""
      t.string :sku
      t.integer :unit_price, null: false
      t.integer :quantity, null: false
      # none：不追蹤庫存、reserved：保留中、sold：已扣庫存、released：已釋放
      t.string :stock_state, null: false, default: "none"
      t.check_constraint "quantity > 0", name: "order_items_quantity_positive"
      t.check_constraint "unit_price >= 0", name: "order_items_price_not_negative"
      t.check_constraint "stock_state IN ('none', 'reserved', 'sold', 'released')", name: "order_items_stock_state_known"
    end

    create_table :order_events do |t|
      t.references :order, null: false, foreign_key: { on_delete: :cascade }
      t.references :user, foreign_key: { on_delete: :nullify }
      t.string :kind, null: false
      t.string :message, null: false
      t.datetime :created_at, null: false
    end

    create_table :inventory_movements do |t|
      t.references :variant, null: false, foreign_key: { on_delete: :cascade }
      t.references :order, foreign_key: { on_delete: :nullify }
      t.references :user, foreign_key: { on_delete: :nullify }
      t.string :kind, null: false
      t.integer :on_hand_delta, null: false, default: 0
      t.integer :reserved_delta, null: false, default: 0
      t.integer :on_hand_after, null: false
      t.integer :reserved_after, null: false
      t.string :note, null: false, default: ""
      t.datetime :created_at, null: false
      t.index [ :variant_id, :created_at ]
    end
  end
end
