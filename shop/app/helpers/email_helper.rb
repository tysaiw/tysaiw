# 信件用的小工具。信箱軟體多半不吃外部樣式，所以這裡（也只有這裡）用行內樣式。
module EmailHelper
  EMAIL_FONT = "font-family:-apple-system,'PingFang TC','Microsoft JhengHei','Noto Sans TC',sans-serif;".freeze

  def email_title(text)
    tag.h1(text, style: "margin:0 0 16px;font-size:24px;line-height:1.4;font-weight:600;color:#17211e;")
  end

  def email_text(text = nil, &block)
    tag.p(text || capture(&block), style: "margin:0 0 16px;font-size:16px;line-height:1.7;color:#17211e;")
  end

  def email_note(text = nil, &block)
    tag.p(text || capture(&block), style: "margin:0 0 16px;font-size:14px;line-height:1.7;color:#59655f;")
  end

  def email_button(label, url)
    tag.p(link_to(label, url, style: "display:inline-block;padding:12px 24px;background:#17211e;color:#ffffff;font-size:16px;text-decoration:none;"), style: "margin:24px 0;")
  end

  # 兩欄的資料列，例如帳號、金額、期限
  def email_facts(facts)
    rows = facts.compact_blank.map do |label, value|
      tag.tr(tag.td(label, style: "#{EMAIL_FONT}padding:10px 16px 10px 0;border-bottom:1px solid #dbe0de;font-size:14px;color:#59655f;white-space:nowrap;vertical-align:top;") +
        tag.td(value, style: "#{EMAIL_FONT}padding:10px 0;border-bottom:1px solid #dbe0de;font-size:16px;color:#17211e;width:100%;"))
    end
    tag.table(safe_join(rows), role: "presentation", width: "100%", cellpadding: "0", cellspacing: "0", style: "margin:0 0 24px;border-top:1px solid #dbe0de;border-collapse:collapse;")
  end

  # HTML 與純文字版共用同一份繳費資料
  def payment_facts(payment)
    {
      "付款方式" => payment.method_label,
      "銀行" => [ payment.bank_code, payment.data["bank_name"] ].compact_blank.join(" "),
      "帳號" => payment.virtual_account,
      "戶名" => payment.data["account_name"],
      (payment.payment_method == "barcode" ? "條碼" : "繳費代碼") => payment.store_code,
      "金額" => money(payment.amount),
      "繳費期限" => local_time(payment.pay_before)
    }.compact_blank
  end
end
