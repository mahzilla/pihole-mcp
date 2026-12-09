# frozen_string_literal: true

require "minitest/autorun"
require "webmock/minitest"
require "json"
require "mcp"

require_relative "../lib/pihole_client"
Dir[File.join(__dir__, "../lib/tools/*.rb")].sort.each { |f| require f }

PIHOLE_TEST_URL = "http://pihole.test"
PIHOLE_CLIENT   = PiholeClient.new(base_url: PIHOLE_TEST_URL, password: "test-password")

# Shared setup for tests that talk to a mocked Pi-hole API.
class PiholeTest < Minitest::Test
  def setup
    WebMock.disable_net_connect!
    PIHOLE_CLIENT.instance_variable_set(:@sid, nil)
    @auth_stub = stub_request(:post, "#{PIHOLE_TEST_URL}/api/auth")
                 .to_return(json_response({ session: { valid: true, sid: "test-sid" } }))
  end

  def json_response(body, status: 200)
    { status: status, body: JSON.generate(body), headers: { "Content-Type" => "application/json" } }
  end

  # Stub a GET to the Pi-hole API that returns the given hash as JSON.
  def stub_api(path, body, query: nil, status: 200)
    stub = stub_request(:get, "#{PIHOLE_TEST_URL}#{path}")
    stub = stub.with(query: query) if query
    stub.to_return(json_response(body, status: status))
  end

  def text_of(response)
    response.content.map { |c| c[:text] }.join("\n")
  end
end
