module Storefront
  class BaseController < ApplicationController
    include AdminIdentity
    include ThemeContext
    include CartContext
    include OrderAccess
    include VisitSource
    include TrackingPolicy

    layout "storefront"
    helper :money, :media, :sections, :storefront

    before_action :ensure_store_open

    rescue_from ActiveRecord::RecordNotFound, with: :render_not_found
    rescue_from ActionController::InvalidAuthenticityToken, with: :render_expired_form

    private
      # 商店關閉時，登入的管理者還是看得到；付款與訂單頁不受影響
      def ensure_store_open
        return if StoreSetting.current.open? || staff?

        response.headers["Retry-After"] = "3600"
        render "storefront/closed", status: :service_unavailable, layout: "bare"
      end

      def render_template(name, **context)
        @template = name
        @context = context
        render "storefront/template"
      end

      def render_not_found
        render "storefront/not_found", status: :not_found, formats: :html
      end

      def render_expired_form
        redirect_back_or_to root_path, alert: "頁面停留太久，表單已經失效。請再送出一次。"
      end

      def too_many_requests
        respond_to do |format|
          format.json { render json: { error: "操作太頻繁，請稍等一下再試" }, status: :too_many_requests }
          format.any { render "storefront/too_many_requests", status: :too_many_requests, formats: :html }
        end
      end
  end
end
