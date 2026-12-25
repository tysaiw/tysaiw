# 後台操作紀錄，只新增不修改
class AuditLog < ApplicationRecord
  # 每個動作都要在這裡有名稱。寫錯字會直接存不進去，不會留下看不懂的紀錄
  ACTIONS = {
    "session.created" => "登入", "session.failed" => "登入失敗", "session.revoked" => "登出其他裝置", "elevation.failed" => "密碼確認失敗",
    "two_factor.enabled" => "開啟兩步驟驗證", "two_factor.disabled" => "關閉兩步驟驗證", "two_factor.codes_regenerated" => "重新產生備援碼", "two_factor.reset" => "重設兩步驟驗證",
    "password.changed" => "更改 Email 或密碼", "profile.updated" => "更新個人資料",
    "user.created" => "新增使用者", "user.updated" => "更新使用者", "user.deleted" => "刪除使用者",
    "product.created" => "新增商品", "product.updated" => "更新商品", "product.deleted" => "刪除商品", "product.duplicated" => "複製商品",
    "product.published" => "上架商品", "product.unpublished" => "下架商品", "product.archived" => "封存商品", "product.collected" => "商品加入系列",
    "collection.created" => "新增系列", "collection.updated" => "更新系列", "collection.deleted" => "刪除系列",
    "media.uploaded" => "上傳圖片", "media.updated" => "更新圖片", "media.deleted" => "刪除圖片", "inventory.adjusted" => "調整庫存",
    "order.updated" => "更新訂單備註或發票", "order.shipped" => "訂單出貨", "order.tracking_updated" => "更新物流單號", "order.delivered" => "訂單送達", "order.cancelled" => "取消訂單",
    "order.marked_paid" => "登記收款", "order.link_resent" => "重寄訂單連結", "order.attention_resolved" => "排除訂單提醒", "order.exported" => "匯出訂單",
    "refund.created" => "退款", "refund.resolved" => "確認退款結果",
    "inquiry.updated" => "更新詢價", "quote.created" => "寄出報價", "quote.revoked" => "撤回報價",
    "shipping_method.created" => "新增配送方式", "shipping_method.updated" => "更新配送方式", "shipping_method.deleted" => "刪除配送方式",
    "payment_provider.updated" => "更新金流設定", "payment_provider.checked" => "測試金流連線", "payment_provider.test_account" => "填入官方測試帳號",
    "theme.created" => "新增版型", "theme.updated" => "更改版型名稱", "theme.activated" => "換上版型", "theme.duplicated" => "複製版型", "theme.deleted" => "刪除版型",
    "theme.published" => "發布版型", "theme.discarded" => "捨棄版型草稿", "theme.restored" => "還原版型版本",
    "menu.updated" => "更新選單", "page.created" => "新增頁面", "page.updated" => "更新頁面", "page.deleted" => "刪除頁面",
    "integration.updated" => "更新數據串接", "integration.removed" => "移除數據串接", "integration.checked" => "測試數據串接", "integration.synced" => "同步數據",
    "settings.updated" => "更新商店設定"
  }.freeze

  belongs_to :user, optional: true

  validates :action, inclusion: { in: ACTIONS.keys }

  scope :recent, -> { order(created_at: :desc, id: :desc) }

  def self.record!(action, subject: nil, details: {}, user: Current.user)
    create!(
      user:, actor_name: user&.name || "系統", action:,
      subject_type: subject&.class&.name, subject_id: subject&.id, subject_label: label_for(subject),
      details:, ip_address: Current.ip_address, created_at: Time.current
    )
  end

  def self.label_for(subject)
    return unless subject

    %i[number full_title title name filename label code].each do |attribute|
      return subject.public_send(attribute).to_s.first(120) if subject.respond_to?(attribute)
    end
    nil
  end

  def readonly? = persisted?
end
