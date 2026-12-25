class ApplicationMailer < ActionMailer::Base
  helper :money, :payment, :email
  default from: -> { email_address_with_name(ENV["MAIL_FROM"].presence || StoreSetting.current.contact_email.presence || "no-reply@example.com", store.name) },
    reply_to: -> { store.contact_email.presence }
  layout "mailer"
  helper_method :store

  private
    def store = @store ||= StoreSetting.current
end
