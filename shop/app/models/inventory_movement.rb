# 庫存異動帳，只新增不修改
class InventoryMovement < ApplicationRecord
  KINDS = {
    "receive" => "進貨", "adjust" => "盤點調整", "reserve" => "下單保留", "release" => "釋放保留",
    "sale" => "售出", "restock" => "退貨入庫"
  }.freeze

  belongs_to :variant
  belongs_to :order, optional: true
  belongs_to :user, optional: true

  validates :kind, inclusion: { in: KINDS.keys }

  scope :recent, -> { order(created_at: :desc, id: :desc) }

  def kind_label = KINDS.fetch(kind)
  def readonly? = persisted?
end
