# 記住顧客是從哪個廣告或網站來的，下單時寫進訂單，後台才能算各來源的實際營收
module VisitSource
  extend ActiveSupport::Concern

  KEYS = %w[utm_source utm_medium utm_campaign utm_content utm_term gclid gbraid wbraid fbclid].freeze

  included { before_action :remember_visit_source, if: -> { request.get? && !request.xhr? } }

  private
    def remember_visit_source
      given = KEYS.filter_map { |key| [ key, params[key].to_s.scrub("").first(200) ] if params[key].is_a?(String) && params[key].present? }.to_h
      referrer = external_referrer
      return if given.empty? && (referrer.nil? || visit_source.present?)

      cookies.signed[:visit_source] = {
        value: given.merge({ "referrer" => referrer, "landing" => request.path.first(200), "at" => Time.current.to_i }.compact),
        expires: 30.days, httponly: true, same_site: :lax, secure: Rails.env.production?
      }
    end

    def visit_source = cookies.signed[:visit_source].then { |value| value.is_a?(Hash) ? value : {} }

    def external_referrer
      host = URI.parse(request.referer.to_s).host
      host if host.present? && host != request.host
    rescue URI::InvalidURIError
      nil
    end

    def order_attribution
      visit_source.slice(*KEYS, "referrer", "landing", "at").merge({
        "fbp" => cookies[:_fbp].to_s[/\A[\w.\-]{1,120}\z/], "fbc" => cookies[:_fbc].to_s[/\A[\w.\-]{1,300}\z/],
        "ga_client_id" => cookies[:_ga].to_s[/\AGA\d\.\d\.(\d+\.\d+)\z/, 1]
      }.compact)
    end
end
