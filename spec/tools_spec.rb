# frozen_string_literal: true

# Each tool is called directly with the Pi-hole API faked by WebMock.
RSpec.describe 'MCP tools' do
  describe GetSummaryTool do
    it 'formats the stats' do
      stub_api('/api/stats/summary', {
                 queries: { total: 1200, blocked: 300, percent_blocked: 25.0, unique_domains: 80 },
                 clients: { active: 7 },
                 gravity: { domains_being_blocked: 150_000 }
               })

      text = text_of(described_class.call)

      expect(text).to match(/Total queries today:\s+1200/).
        and match(/Percent blocked:\s+25.0%/).
        and match(/Active clients:\s+7/).
        and match(/Gravity list size:\s+150000/)
    end

    it 'returns an error response instead of raising' do
      stub_api('/api/stats/summary', { error: { key: 'api_seats_exceeded', message: 'API seats exceeded' } },
               status: 429)

      response = described_class.call

      expect(response).to be_error
      expect(text_of(response)).to include('Error: API seats exceeded')
    end
  end

  describe GetQueriesTool do
    it 'caps the limit at 100 and flags blocked queries' do
      queries = [
        { domain: 'ads.example.com', status: 'GRAVITY', client: { ip: '10.0.0.5', name: 'laptop' } },
        { domain: 'example.org', status: 'FORWARDED', client: { ip: '10.0.0.6', name: nil } }
      ]
      stub_api('/api/queries', { queries: queries }, query: { length: '100' })

      text = text_of(described_class.call(limit: 500))

      expect(text).to match(/🚫 ads\.example\.com.*client: laptop/).
        and match(/✅ example\.org.*client: 10\.0\.0\.6/)
    end
  end

  describe GetTopDomainsTool do
    it 'requests permitted and blocked domains separately' do
      stub_api('/api/stats/top_domains', { domains: [{ domain: 'example.org', count: 50 }] },
               query: { count: '5' })
      stub_api('/api/stats/top_domains', { domains: [{ domain: 'ads.example.com', count: 9 }] },
               query: { count: '5', blocked: 'true' })

      text = text_of(described_class.call(limit: 5))

      expect(text).to match(/Top 5 Queried Domains\n.*\n 1\. example\.org\s+50 queries/).
        and match(/Top 5 Blocked Domains\n.*\n 1\. ads\.example\.com\s+9 blocks/)
    end
  end

  describe GetBlockingStatusTool do
    it 'shows a temporary override' do
      stub_api('/api/dns/blocking', { blocking: false, timer: 120 })

      expect(text_of(described_class.call)).to include('DISABLED').and include('expires in: 120s')
    end
  end

  describe GetRecentBlockedTool do
    it 'shows the domain name, not the raw array' do
      stub_api('/api/stats/recent_blocked', { blocked: ['ads.example.com'], took: 0.001 })

      expect(text_of(described_class.call)).to eq('🚫 Most recently blocked: ads.example.com')
    end
  end

  describe ListDomainsTool do
    it 'filters by type and kind in the URL path' do
      domains = [{ domain: '(^|\\.)ads\\.example\\.com$', type: 'deny', kind: 'regex', enabled: true }]
      stub_api('/api/domains/deny/regex', { domains: domains })

      text = text_of(described_class.call(type: 'deny_regex'))

      expect(text).to include('deny_regex (1 total)').and include('[deny/regex] (^|\\.)ads')
    end

    it 'includes every kind when given only a type' do
      stub_api('/api/domains/allow', { domains: [] })

      expect(text_of(described_class.call(type: 'allow'))).to eq('No domains found (type: allow).')
    end
  end

  describe SearchDomainTool do
    it 'reports a domain that is on no list' do
      stub_api('/api/search/nothing.example.com', { search: { domains: [], gravity: [] } })

      text = text_of(described_class.call(domain: 'nothing.example.com'))

      expect(text).to include('was not found on any Pi-hole list')
    end
  end

  describe GetVersionTool do
    it 'reports an unreachable Pi-hole as an error' do
      stub_request(:post, "#{PIHOLE_TEST_URL}/api/auth").to_raise(SocketError.new('getaddrinfo failed'))

      response = described_class.call

      expect(response).to be_error
      expect(text_of(response)).to include('Could not reach Pi-hole')
    end
  end
end
