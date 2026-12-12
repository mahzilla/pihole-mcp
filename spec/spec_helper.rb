# frozen_string_literal: true

require 'webmock/rspec'
require 'json'
require 'mcp'

require_relative '../lib/pihole_client'
Dir[File.join(__dir__, '../lib/tools/*.rb')].each { |f| require f }

PIHOLE_TEST_URL = 'http://pihole.test'
PIHOLE_CLIENT   = PiholeClient.new(base_url: PIHOLE_TEST_URL, password: 'test-password')

# Helpers for faking the Pi-hole API with WebMock.
module PiholeHelpers
  def json_response(body, status: 200)
    { status: status, body: JSON.generate(body), headers: { 'Content-Type' => 'application/json' } }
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

RSpec.configure do |config|
  config.include PiholeHelpers
  config.disable_monkey_patching!
  config.order = :random
  Kernel.srand config.seed

  config.expect_with(:rspec) { |c| c.syntax = :expect }
  config.mock_with(:rspec) { |m| m.verify_partial_doubles = true }

  # Every example starts logged out, with a login endpoint that succeeds.
  config.before do
    WebMock.disable_net_connect!
    PIHOLE_CLIENT.instance_variable_set(:@sid, nil)
    stub_request(:post, "#{PIHOLE_TEST_URL}/api/auth").
      to_return(json_response({ session: { valid: true, sid: 'test-sid' } }))
  end
end
