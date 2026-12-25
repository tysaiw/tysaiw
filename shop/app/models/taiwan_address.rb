# 縣市、鄉鎮市區與三碼郵遞區號
module TaiwanAddress
  DISTRICTS = JSON.parse(Rails.root.join("config/data/taiwan_districts.json").read).freeze

  module_function

  def cities = DISTRICTS.keys
  def districts(city) = DISTRICTS.fetch(city, {})
  def postal_code(city, district) = DISTRICTS.dig(city, district)
  def valid?(city, district) = postal_code(city, district).present?
end
