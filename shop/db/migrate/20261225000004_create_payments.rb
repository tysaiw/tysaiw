class CreatePayments < ActiveRecord::Migration[8.1]
  def change
    create_table :payment_providers do |t|
      t.string :code, null: false, index: { unique: true }
      t.boolean :enabled, null: false, default: false
      t.boolean :test_mode, null: false, default: true
      t.text :credentials
      t.string :enabled_methods, array: true, null: false, default: []
      t.integer :position, null: false, default: 0
      # 測試連線的結果，測試與正式分開記：{"test" => {"ok", "message", "at"}, "live" => {...}}
      t.jsonb :checks, null: false, default: {}
      t.timestamps
    end

    create_table :payments do |t|
      t.references :order, null: false, foreign_key: true
      t.string :provider, null: false
      t.string :payment_method, null: false
      t.string :status, null: false, default: "pending"
      t.string :merchant_trade_no, null: false
      t.string :provider_trade_no
      t.integer :amount, null: false
      t.integer :refunded_amount, null: false, default: 0
      t.boolean :test_mode, null: false, default: false
      t.boolean :simulated, null: false, default: false

      # ATM 與超商代碼的繳費資訊
      t.string :bank_code
      t.text :virtual_account
      t.text :store_code
      t.datetime :pay_before

      t.string :card_last4
      t.string :auth_code
      t.string :channel
      t.string :failure_code
      t.string :failure_message
      t.datetime :paid_at
      t.datetime :last_queried_at
      t.jsonb :data, null: false, default: {}
      t.timestamps

      t.index [ :provider, :merchant_trade_no ], unique: true
      t.index [ :provider, :provider_trade_no ]
      t.index [ :status, :created_at ]
      t.check_constraint "amount > 0", name: "payments_amount_positive"
      t.check_constraint "refunded_amount >= 0 AND refunded_amount <= amount", name: "payments_refund_within_amount"
      t.check_constraint "status IN ('pending', 'awaiting', 'paid', 'failed', 'expired')", name: "payments_status_known"
    end

    create_table :payment_events do |t|
      t.references :payment, foreign_key: { on_delete: :nullify }
      t.string :provider, null: false
      t.string :kind, null: false
      t.boolean :verified
      t.string :outcome, null: false, default: ""
      t.jsonb :payload, null: false, default: {}
      t.string :ip_address
      t.datetime :created_at, null: false
      t.index [ :provider, :created_at ]
    end

    create_table :refunds do |t|
      t.references :order, null: false, foreign_key: true
      t.references :payment, null: false, foreign_key: true
      t.references :user, foreign_key: { on_delete: :nullify }
      t.integer :amount, null: false
      t.string :status, null: false, default: "pending"
      t.string :reason, null: false, default: ""
      t.boolean :restock, null: false, default: false
      t.boolean :manual, null: false, default: false
      t.string :provider_ref
      t.string :failure_message
      t.timestamps
      t.check_constraint "amount > 0", name: "refunds_amount_positive"
      t.check_constraint "status IN ('pending', 'succeeded', 'failed', 'unknown')", name: "refunds_status_known"
    end
  end
end
