# 顧客不用註冊就能看訂單：信裡的私密連結或付款完成後，會在瀏覽器留下這張訂單的通行 cookie。
# 每張訂單一個 cookie，從金流跨站導回時才不會蓋掉其他訂單的。
module OrderAccess
  extend ActiveSupport::Concern

  private
    def grant_order_access(order)
      cookies.encrypted[order_cookie(order.number)] = { value: order.id, expires: 90.days, httponly: true, same_site: :lax, secure: Rails.env.production? }
    end

    def accessible_order(number)
      id = cookies.encrypted[order_cookie(number)]
      Order.find_by(number: number.to_s, id:) if id
    end

    def order_cookie(number) = "order_#{number.to_s.gsub(/[^A-Za-z0-9]/, "")}"
end
