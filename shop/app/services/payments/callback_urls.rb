module Payments
  # 交給金流的各種回傳網址
  module CallbackUrls
    module_function

    def for(payment, base_url:)
      helpers = Rails.application.routes.url_helpers
      absolute = ->(path) { "#{base_url}#{path}" }
      provider = payment.provider
      back = absolute.(helpers.order_path(payment.order))
      # 銀行匯款沒有金流公司，不會有人回傳
      return { back: } if provider == "bank_transfer"

      {
        notify: absolute.(helpers.payment_notify_path(provider:)),
        return: absolute.(helpers.payment_return_path(provider:)),
        instructions: absolute.(helpers.payment_instructions_path(provider:)),
        instructions_return: absolute.(helpers.payment_instructions_return_path(provider:)),
        cancel: absolute.(helpers.payment_cancel_path(provider:)),
        back:
      }
    end
  end
end
