# 統一編號檢查碼。2023 年起改為能被 5 整除即可，同時相容舊號。
class TaxIdValidator < ActiveModel::EachValidator
  WEIGHTS = [ 1, 2, 1, 2, 1, 2, 4, 1 ].freeze

  def self.valid?(value)
    return false unless value.to_s.match?(/\A\d{8}\z/)

    digits = value.chars.map(&:to_i)
    sum = digits.zip(WEIGHTS).sum { |digit, weight| (digit * weight).digits.sum }
    (sum % 5).zero? || (digits[6] == 7 && ((sum + 1) % 5).zero?)
  end

  def validate_each(record, attribute, value)
    record.errors.add(attribute, "不是有效的統一編號") unless self.class.valid?(value)
  end
end
