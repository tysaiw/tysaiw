ENV["RAILS_ENV"] ||= "test"
require_relative "../config/environment"
require "rails/test_help"
require "webmock/minitest"
require_relative "support/factories"
require_relative "support/platform_stubs"
require_relative "support/sign_in"

WebMock.disable_net_connect!

module ActiveSupport
  class TestCase
    include ActiveJob::TestHelper
    include Factories
    include PlatformStubs

    parallelize(workers: :number_of_processors)

    setup do
      Rails.cache.clear
      PaymentSimulator.reset!
      Current.reset
    end
  end
end

class ActionDispatch::IntegrationTest
  include SignIn
end
