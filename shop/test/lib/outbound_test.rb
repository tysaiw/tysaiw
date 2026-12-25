require "test_helper"
require "socket"

class OutboundTest < ActiveSupport::TestCase
  # 假的代理伺服器：記下第一行就拒絕，不會真的連出去
  setup do
    @proxy = TCPServer.new("127.0.0.1", 0)
    @lines = Queue.new
    @thread = Thread.new do
      loop do
        client = @proxy.accept
        @lines << client.gets.to_s.strip
        client.write("HTTP/1.1 403 Forbidden\r\nConnection: close\r\n\r\n")
        client.close
      end
    end
    @previous = %w[https_proxy HTTPS_PROXY no_proxy NO_PROXY].to_h { |key| [ key, ENV[key] ] }
    @previous.each_key { |key| ENV.delete(key) }
    ENV["HTTPS_PROXY"] = "http://127.0.0.1:#{@proxy.addr[1]}"
    WebMock.allow_net_connect!
  end

  teardown do
    WebMock.disable_net_connect!
    @previous.each { |key, value| ENV[key] = value }
    @thread.kill
    @proxy.close
  end

  test "主機規定走代理伺服器時，金流與數據都從代理出去" do
    error = assert_raises(Gateways::Rejected) { Gateways::Http.get("https://payment.ecpay.com.tw/") }
    assert_equal "connect", error.code
    assert_equal "CONNECT payment.ecpay.com.tw:443 HTTP/1.1", @lines.pop(timeout: 5)

    error = assert_raises(Analytics::Error) { Analytics::Http.get("https://graph.facebook.com/") }
    assert_equal "network", error.code
    assert_equal "CONNECT graph.facebook.com:443 HTTP/1.1", @lines.pop(timeout: 5)
  end

  test "只連 HTTPS，數據只連清單上的主機" do
    assert_raises(ArgumentError) { Gateways::Http.get("http://payment.ecpay.com.tw/") }
    assert_raises(ArgumentError) { Analytics::Http.get("http://graph.facebook.com/") }
    assert_raises(ArgumentError) { Analytics::Http.get("https://169.254.169.254/latest/meta-data") }
    assert @lines.empty?
  end
end
