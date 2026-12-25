class OrderEvent < ApplicationRecord
  belongs_to :order
  belongs_to :user, optional: true

  def readonly? = persisted?
end
