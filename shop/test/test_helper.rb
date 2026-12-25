ENV["RAILS_ENV"] ||= "test"
require_relative "../config/environment"
require "rails/test_help"
require "webmock/minitest"
require_relative "support/factories"

WebMock.disable_net_connect!

module ActiveSupport
  class TestCase
    include ActiveJob::TestHelper
    include Factories

    parallelize(workers: :number_of_processors)

    setup do
      Rails.cache.clear
      PaymentSimulator.reset!
      Current.reset
    end
  end
end
