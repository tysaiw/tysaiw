Rails.application.routes.draw do
  get "up" => "rails/health#show", as: :rails_health_check

  get "media/:public_id/:size" => "media#show", as: :media,
    constraints: { public_id: /[a-z0-9]{16}/, size: /thumb|small|medium|large/ }
  get "theme.css" => "theme_stylesheets#show", as: :theme_stylesheet, defaults: { format: :css }
  get "sitemap.xml" => "seo#sitemap", as: :sitemap, defaults: { format: :xml }
  get "robots.txt" => "seo#robots", as: :robots, defaults: { format: :text }

  # 金流回傳。這些網址由金流公司或顧客的瀏覽器從外部呼叫，靠簽章驗證身分
  scope "payments/:provider", controller: "payment_callbacks", constraints: { provider: /ecpay|newebpay|line_pay/ } do
    post "notify", action: :notify, as: :payment_notify
    match "return", action: :return, via: %i[get post], as: :payment_return
    post "instructions", action: :instructions, as: :payment_instructions
    post "instructions-return", action: :instructions_return, as: :payment_instructions_return
    get "cancel", action: :cancel, as: :payment_cancel
  end

  scope module: :storefront do
    root "home#show"
    resources :products, only: %i[show], param: :slug do
      resources :inquiries, only: %i[create]
    end
    resources :collections, only: %i[index show], param: :slug
    resources :pages, only: %i[show], param: :slug
    get "search" => "searches#show", as: :search

    resource :cart, only: %i[show]
    resources :cart_items, only: %i[create update destroy], path: "cart/items"
    resource :checkout, only: %i[show create]

    get "q/:token" => "quotes#show", as: :quote
    post "q/:token" => "quotes#create"

    get "o/:token" => "order_accesses#show", as: :order_access
    get "orders/lookup" => "order_lookups#new", as: :order_lookup
    post "orders/lookup" => "order_lookups#create"
    resources :orders, only: %i[show], param: :number do
      resources :payments, only: %i[create], controller: "order_payments"
      get "status", on: :member
    end
  end

  namespace :admin do
    root "dashboard#show"

    resource :session, only: %i[new create destroy]
    resource :otp_challenge, only: %i[new create]
    resource :two_factor, only: %i[show create destroy], controller: "two_factors" do
      post :recovery_codes
    end
    resource :elevation, only: %i[new create]
    resource :profile, only: %i[show update]
    resources :admin_sessions, only: %i[destroy]

    resources :products, param: :slug, except: %i[show] do
      patch :bulk, on: :collection
      post :duplicate, on: :member
    end
    resources :collections, param: :slug, except: %i[show]
    resources :media_assets, only: %i[index create update destroy], path: "media"
    resources :inventory, only: %i[index show], controller: "inventory" do
      post :adjust, on: :member
    end

    resources :orders, only: %i[index show update], param: :number do
      get :export, on: :collection
      member do
        post :ship
        post :deliver
        post :cancel
        post :mark_paid
        post :resend_link
        post :resolve_attention
        post :query_payments
      end
      resources :refunds, only: %i[create]
    end
    resources :refunds, only: [] do
      post :resolve, on: :member
    end
    resources :inquiries, only: %i[index show update] do
      resources :quotes, only: %i[create]
    end
    resources :quotes, only: %i[destroy]
    resources :shipping_methods, except: %i[show]

    resources :payment_providers, only: %i[index edit update], param: :code, path: "payments" do
      member do
        post :check
        post :use_test_account
      end
    end
    resources :payment_events, only: %i[index show], path: "payment-events"

    resources :themes, only: %i[index create update destroy] do
      member do
        post :activate
        post :duplicate
        get :editor
        patch :draft
        post :publish
        post :discard
      end
      resources :theme_versions, only: %i[index], path: "versions" do
        post :restore, on: :member
      end
    end
    get "pickers/products" => "pickers#products", as: :products_picker
    get "pickers/collections" => "pickers#collections", as: :collections_picker
    resources :menus, only: %i[index edit update], param: :handle
    resources :pages, param: :slug, except: %i[show]

    get "analytics" => "analytics#show", as: :analytics
    get "integrations/google/connect" => "google_connections#new", as: :google_connect
    get "integrations/google/callback" => "google_connections#create", as: :google_callback
    resources :integrations, only: %i[index edit update destroy], param: :code do
      member do
        post :check
        post :sync
      end
    end

    resource :settings, only: %i[show update]
    resources :users, except: %i[show] do
      post :reset_two_factor, on: :member
    end
    resources :audit_logs, only: %i[index], path: "audit-log"
  end

  mount PaymentSimulator::App => "/__simulator" if defined?(PaymentSimulator::App)

  # 放在最後。程式掃描常見的 .php、.env 之類的網址不走這裡，直接回靜態的 404
  get "*path", to: "storefront/missing_pages#show", constraints: ->(request) { request.format.html? && !request.path.start_with?("/rails/", "/admin/") }
end
