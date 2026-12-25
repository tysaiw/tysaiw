class SeoController < ApplicationController
  def sitemap
    @products = Product.on_sale.select(:id, :slug, :updated_at).order(:id).limit(40_000)
    @collections = Collection.published.select(:id, :slug, :updated_at)
    @pages = Page.published.select(:id, :slug, :updated_at)
    expires_in 1.hour, public: true
  end

  def robots
    expires_in 1.hour, public: true
    open = StoreSetting.current.open?
    render plain: <<~TXT
      User-agent: *
      #{open ? "Disallow: /admin\nDisallow: /cart\nDisallow: /checkout\nDisallow: /orders\nDisallow: /q/\nDisallow: /o/\nDisallow: /search" : "Disallow: /"}

      Sitemap: #{sitemap_url}
    TXT
  end
end
