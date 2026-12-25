module MoneyHelper
  def money(amount)
    "NT$#{number_with_delimiter(amount.to_i)}"
  end

  def local_time(time, format = "%Y/%m/%d %H:%M")
    time&.in_time_zone&.strftime(format)
  end
end
