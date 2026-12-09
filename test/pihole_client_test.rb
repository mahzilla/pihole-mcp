# frozen_string_literal: true

require 'test_helper'

class PiholeClientTest < PiholeTest
  def test_logs_in_once_and_sends_the_session_id
    stub_request(:get, "#{PIHOLE_TEST_URL}/api/stats/summary").
      with(headers: { 'sid' => 'test-sid' }).
      to_return(json_response({ queries: { total: 1 } }))

    2.times { PIHOLE_CLIENT.summary }

    assert_requested @auth_stub, times: 1, body: { password: 'test-password' }.to_json
  end

  def test_logs_in_again_and_retries_when_the_session_expires
    stub_request(:get, "#{PIHOLE_TEST_URL}/api/stats/summary").
      to_return(json_response({ error: { key: 'unauthorized', message: 'Unauthorized' } }, status: 401)).
      then.to_return(json_response({ queries: { total: 42 } }))

    data = PIHOLE_CLIENT.summary

    assert_equal 42, data.dig('queries', 'total')
    assert_requested @auth_stub, times: 2
  end

  def test_raises_api_error_with_pihole_error_details
    stub_api('/api/stats/summary', { error: { key: 'bad_request', message: 'Bad request', hint: 'Try again' } },
             status: 400)

    error = assert_raises(PiholeClient::ApiError) { PIHOLE_CLIENT.summary }
    assert_equal 'Bad request', error.message
    assert_equal 400, error.code
    assert_equal 'bad_request', error.key
  end

  def test_explains_a_rejected_password
    # This is the body Pi-hole v6 sends for a wrong password.
    rejected = { session: { valid: false, sid: nil, message: 'password incorrect' } }
    stub_request(:post, "#{PIHOLE_TEST_URL}/api/auth").to_return(json_response(rejected, status: 401))

    error = assert_raises(PiholeClient::ApiError) { PIHOLE_CLIENT.summary }

    assert_equal 'Pi-hole login failed: password incorrect. Check PIHOLE_PASSWORD.', error.message
  end

  def test_accepts_responses_with_duplicate_keys
    # Real Pi-hole search output repeats "type" inside one result.
    body = '{"search":{"domains":[],"gravity":[{"domain":"ads.example.com","type":"block","type":"gravity"}]}}'
    stub_request(:get, "#{PIHOLE_TEST_URL}/api/search/ads.example.com").
      to_return(status: 200, body: body, headers: { 'Content-Type' => 'application/json' })

    result = PIHOLE_CLIENT.search_domain('ads.example.com')

    assert_equal 'gravity', result.dig('search', 'gravity', 0, 'type')
  end

  def test_wraps_connection_failures_in_api_error
    stub_request(:get, "#{PIHOLE_TEST_URL}/api/stats/summary").to_raise(Errno::ECONNREFUSED)

    error = assert_raises(PiholeClient::ApiError) { PIHOLE_CLIENT.summary }
    assert_match(/Could not reach Pi-hole/, error.message)
  end
end
