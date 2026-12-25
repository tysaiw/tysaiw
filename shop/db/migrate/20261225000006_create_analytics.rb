class CreateAnalytics < ActiveRecord::Migration[8.1]
  def change
    create_table :integrations do |t|
      t.string :code, null: false, index: { unique: true }
      t.text :credentials
      t.jsonb :config, null: false, default: {}
      t.boolean :enabled, null: false, default: false
      t.datetime :last_synced_at
      t.string :last_error
      t.timestamps
    end

    # 每日指標：source 為 ga4、gsc、meta
    create_table :metric_days do |t|
      t.string :source, null: false
      t.date :date, null: false
      t.jsonb :data, null: false, default: {}
      t.timestamps
      t.index [ :source, :date ], unique: true
    end

    # 排行類資料（熱門查詢、廣告活動、流量管道），每個期間留最新一份
    create_table :metric_snapshots do |t|
      t.string :source, null: false
      t.string :kind, null: false
      t.integer :days, null: false
      t.jsonb :rows, null: false, default: []
      t.datetime :fetched_at, null: false
      t.index [ :source, :kind, :days ], unique: true
    end
  end
end
