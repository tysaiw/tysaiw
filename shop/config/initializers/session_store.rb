# __Host- 前綴讓瀏覽器拒絕子網域或非 HTTPS 來源覆寫這個 cookie
Rails.application.config.session_store :cookie_store,
  key: Rails.env.production? ? "__Host-shop_session" : "shop_session",
  secure: Rails.env.production?,
  httponly: true,
  same_site: :lax
