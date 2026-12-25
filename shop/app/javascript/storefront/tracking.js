// GA4 與 Meta 像素。後台沒有填編號時，頁面上不會有設定，這個檔案什麼都不做
const PIXEL_EVENTS = { view_item: "ViewContent", add_to_cart: "AddToCart", begin_checkout: "InitiateCheckout", purchase: "Purchase" }
const element = document.getElementById("tracking")

if (element) {
  const config = JSON.parse(element.textContent)
  const load = (src) => { const script = document.createElement("script"); script.async = true; script.src = src; document.head.append(script) }

  if (config.ga4) {
    window.dataLayer = window.dataLayer || []
    window.gtag = function() { window.dataLayer.push(arguments) }
    window.gtag("js", new Date())
    window.gtag("config", config.ga4, { page_location: cleanUrl().href })
    load(`https://www.googletagmanager.com/gtag/js?id=${encodeURIComponent(config.ga4)}`)
  }
  if (config.pixel) {
    const fbq = window.fbq = function() { fbq.callMethod ? fbq.callMethod(...arguments) : fbq.queue.push(arguments) }
    window._fbq = fbq
    Object.assign(fbq, { push: fbq, loaded: true, version: "2.0", queue: [] })
    fbq("init", config.pixel)
    fbq("track", "PageView")
    load("https://connect.facebook.net/en_US/fbevents.js")
  }

  if (config.event) send(config, config.event)
  document.addEventListener("shop:added", ({ detail }) => {
    const value = Number(detail.total.replace(/[^\d]/g, ""))
    send(config, { name: "add_to_cart", currency: "TWD", value, items: [ { item_name: detail.title, quantity: detail.added } ] })
  })
}

// 購買事件只送一次，送完就把網址上的標記拿掉
if (new URLSearchParams(window.location.search).has("paid")) window.history.replaceState(null, "", cleanUrl())

function cleanUrl() {
  const url = new URL(window.location.href)
  url.searchParams.delete("paid")
  return url
}

function send(config, { name, event_id, ...data }) {
  if (config.ga4) window.gtag("event", name, data)
  if (config.pixel) {
    const payload = { currency: data.currency, value: data.value, content_type: "product", content_ids: data.items?.map((item) => item.item_id).filter(Boolean) }
    window.fbq("track", PIXEL_EVENTS[name], payload, event_id ? { eventID: event_id } : undefined)
  }
}
