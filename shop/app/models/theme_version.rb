class ThemeVersion < ApplicationRecord
  belongs_to :theme
  belongs_to :user, optional: true

  def readonly? = persisted?
end
