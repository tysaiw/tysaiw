class CreateAdminIdentity < ActiveRecord::Migration[8.1]
  def change
    create_table :users do |t|
      t.string :name, null: false
      t.string :email_address, null: false
      t.string :password_digest, null: false
      t.string :role, null: false, default: "editor"
      t.boolean :active, null: false, default: true
      t.text :otp_secret
      t.datetime :otp_enabled_at
      t.bigint :otp_last_step
      t.text :recovery_code_digests
      t.integer :failed_sign_ins, null: false, default: 0
      t.datetime :locked_until
      t.datetime :last_sign_in_at
      t.timestamps

      t.index "lower(email_address)", unique: true, name: "index_users_on_lower_email"
      t.check_constraint "role IN ('owner', 'manager', 'editor')", name: "users_role_known"
    end

    create_table :admin_sessions do |t|
      t.references :user, null: false, foreign_key: { on_delete: :cascade }
      t.string :token_digest, null: false, index: { unique: true }
      t.string :ip_address
      t.string :user_agent
      t.datetime :last_seen_at, null: false
      t.datetime :expires_at, null: false
      t.datetime :elevated_at
      t.timestamps
    end

    create_table :audit_logs do |t|
      t.references :user, foreign_key: { on_delete: :nullify }
      t.string :actor_name, null: false
      t.string :action, null: false
      t.string :subject_type
      t.bigint :subject_id
      t.string :subject_label
      t.jsonb :details, null: false, default: {}
      t.string :ip_address
      t.datetime :created_at, null: false

      t.index [ :subject_type, :subject_id ]
      t.index :created_at
    end
  end
end
