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

  describe GetQueriesTool, 'with an unnamed client' do
    it 'shows the address' do
      queries = [{ domain: 'example.org', status: 'CACHE', client: { ip: '10.0.0.6', name: '' } }]
      stub_api('/api/queries', { queries: queries }, query: { length: '20' })

      expect(text_of(described_class.call)).to end_with('client: 10.0.0.6')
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

  describe GetTopClientsTool do
    it 'shows only the address for a client with no name' do
      clients = [{ ip: '10.0.0.5', name: 'laptop', count: 20 }, { ip: '10.0.0.6', name: '', count: 9 }]
      stub_api('/api/stats/top_clients', { clients: clients }, query: { count: '10' })

      text = text_of(described_class.call)

      expect(text).to match(/1\. laptop \(10\.0\.0\.5\)\s+20 queries/).
        and match(/2\. 10\.0\.0\.6\s+9 queries/)
    end
  end

  describe GetUpstreamsTool do
    it 'shows each share of all queries' do
      upstreams = [{ ip: 'cache', name: 'cache', count: 150 }, { ip: '10.0.0.1', name: '', count: 40 }]
      stub_api('/api/stats/upstreams', { upstreams: upstreams, total_queries: 200 })

      text = text_of(described_class.call)

      expect(text).to match(/cache\s+150 queries — 75\.0%/).
        and match(/10\.0\.0\.1\s+40 queries — 20\.0%/).
        and include('may not add up to 100%')
    end
  end

  describe GetInterfacesTool do
    it 'shows the state Pi-hole reports, including unknown' do
      interfaces = [{ name: 'lo', state: 'unknown' }, { name: 'eth0', state: 'up' }, { name: 'wlan0', state: 'down' }]
      stub_api('/api/network/interfaces', { interfaces: interfaces })

      text = text_of(described_class.call)

      expect(text).to match(/lo\s+\[UNKNOWN\]/).and match(/eth0\s+\[UP\].*\n.*wlan0\s+\[DOWN\]/)
    end
  end

  describe GetBlockingStatusTool do
    { 'enabled' => 'ENABLED', 'disabled' => 'DISABLED', 'failed' => 'FAILED', 'unknown' => 'UNKNOWN' }.
      each do |status, label|
        it "reports #{status} blocking" do
          stub_api('/api/dns/blocking', { blocking: status, timer: nil })

          expect(text_of(described_class.call)).to end_with(" #{label}")
        end
      end

    it 'shows a temporary override' do
      stub_api('/api/dns/blocking', { blocking: 'disabled', timer: 119.4531 })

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

  describe GetDiagnosisMessagesTool do
    let(:messages) do
      [
        { id: 1, timestamp: 1_767_100_000.5, type: 'RATE_LIMIT',
          plain: 'Rate-limiting 10.0.0.5 for at least 5 seconds',
          html: 'Rate-limiting <code>10.0.0.5</code> for at least 5 seconds' },
        { id: 2, timestamp: 1_767_100_060, type: 'DNSMASQ_CONFIG',
          plain: 'bad option at line 3', html: 'bad option at line 3' }
      ]
    end

    it 'shows the type, time and plain text of each message' do
      stub_api('/api/info/messages', { messages: messages, took: 0.001 })
      first, second = messages.map { |m| Time.at(m[:timestamp]).strftime('%Y-%m-%d %H:%M %Z') }

      text = text_of(described_class.call)

      expect(text).to include("⚠️  [RATE_LIMIT] #{first}\n     Rate-limiting 10.0.0.5 for at least 5 seconds").
        and include("🔴 [DNSMASQ_CONFIG] #{second}\n     bad option at line 3")
    end

    it 'says so when there are no messages' do
      stub_api('/api/info/messages', { messages: [], took: 0.001 })

      expect(text_of(described_class.call)).to eq('✅ No diagnosis messages — Pi-hole looks healthy!')
    end
  end

  describe GetVersionTool do
    it 'handles the plain version strings Docker reports' do
      docker = { local: '2025.01.0', remote: '2025.02.0' }
      core   = { local: { version: 'v6.1' }, remote: { version: 'v6.1' } }
      stub_api('/api/info/version', { version: { core: core, docker: docker } })

      text = text_of(described_class.call)

      expect(text).to match(/core\s+v6\.1$/).and match(/docker\s+2025\.01\.0 .*2025\.02\.0 available/)
    end

    it 'reports an unreachable Pi-hole as an error' do
      stub_request(:post, "#{PIHOLE_TEST_URL}/api/auth").to_raise(SocketError.new('getaddrinfo failed'))

      response = described_class.call

      expect(response).to be_error
      expect(text_of(response)).to include('Could not reach Pi-hole')
    end
  end
end
