module PaymentHelper
  # 店員要刷的條碼。不管佈景是什麼顏色，一律白底黑線。
  # 寬度用原始大小，線條才會剛好落在像素上；放不下時才由樣式縮小
  def barcode(text)
    width, bars = Code39.bars(text)
    return unless width

    path = bars.map { |x, size| "M#{x} 0h#{size}v60h-#{size}z" }.join
    tag.svg(width:, viewBox: "0 0 #{width} 60", preserveAspectRatio: "none", role: "img", "aria-label": "條碼 #{text}", "shape-rendering": "crispEdges") do
      safe_join([ tag.rect(width:, height: 60, fill: "#fff"), tag.path(d: path, fill: "#000") ])
    end
  end

  # 信箱軟體大多不顯示 SVG，條碼只放在訂單頁
  def payment_how_to(payment)
    return "請在期限前到超商，打開訂單頁把三段條碼給店員刷。" if payment.payment_method == "barcode"

    "請在期限前用下面的資料付款，金額要完全一樣。"
  end

  # 繳費後多久會更新，訂單頁和信件共用
  def payment_wait_note(payment)
    if payment.provider == "bank_transfer"
      "匯款備註請填訂單編號 #{payment.order.number}。不用另外回報，我們對到帳就會更新訂單並寄信通知你。"
    elsif payment.slow?
      "繳費後 1 到 5 個工作天才會入帳，入帳後會更新訂單並寄信通知你。收據請先留著。"
    else
      "繳費後最晚約一小時會更新訂單，並寄信通知你。"
    end
  end
end
