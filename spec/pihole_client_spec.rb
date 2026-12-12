# frozen_string_literal: true

RSpec.describe PiholeClient do
  subject(:client) { PIHOLE_CLIENT }

  let(:auth_url) { "#{PIHOLE_TEST_URL}/api/auth" }
  let(:summary_url) { "#{PIHOLE_TEST_URL}/api/stats/summary" }

  describe 'authentication' do
    it 'logs in once and reuses the session ID' do
      stub_request(:get, summary_url).
        with(headers: { 'sid' => 'test-sid' }).
        to_return(json_response({ queries: { total: 1 } }))

      2.times { client.summary }

      expect(a_request(:post, auth_url).with(body: { password: 'test-password' }.to_json)).to have_been_made.once
    end

    it 'logs in again and retries when the session expires' do
      stub_request(:get, summary_url).
        to_return(json_response({ error: { key: 'unauthorized', message: 'Unauthorized' } }, status: 401)).
        then.to_return(json_response({ queries: { total: 42 } }))

      expect(client.summary.dig('queries', 'total')).to eq(42)
      expect(a_request(:post, auth_url)).to have_been_made.twice
    end

    it 'explains a rejected password' do
      # This is the body Pi-hole v6 sends for a wrong password.
      rejected = { session: { valid: false, sid: nil, message: 'password incorrect' } }
      stub_request(:post, auth_url).to_return(json_response(rejected, status: 401))

      expect { client.summary }.to raise_error(
        PiholeClient::ApiError, 'Pi-hole login failed: password incorrect. Check PIHOLE_PASSWORD.'
      )
    end
  end

  describe 'error handling' do
    it 'raises ApiError with the details Pi-hole returns' do
      stub_api('/api/stats/summary', { error: { key: 'bad_request', message: 'Bad request', hint: 'Try again' } },
               status: 400)

      expect { client.summary }.to raise_error(PiholeClient::ApiError) { |error|
        expect(error).to have_attributes(message: 'Bad request', code: 400, key: 'bad_request')
      }
    end

    it 'wraps connection failures in ApiError' do
      stub_request(:get, summary_url).to_raise(Errno::ECONNREFUSED)

      expect { client.summary }.to raise_error(PiholeClient::ApiError, /Could not reach Pi-hole/)
    end
  end

  describe 'response parsing' do
    it 'accepts duplicate keys, keeping the last value' do
      # Real Pi-hole search output repeats "type" inside one result.
      body = '{"search":{"domains":[],"gravity":[{"domain":"ads.example.com","type":"block","type":"gravity"}]}}'
      stub_request(:get, "#{PIHOLE_TEST_URL}/api/search/ads.example.com").
        to_return(status: 200, body: body, headers: { 'Content-Type' => 'application/json' })

      result = client.search_domain('ads.example.com')

      expect(result.dig('search', 'gravity', 0, 'type')).to eq('gravity')
    end
  end
end
