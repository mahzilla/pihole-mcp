# frozen_string_literal: true

require 'test_helper'

class ToolsTest < PiholeTest
  def test_get_summary_formats_the_stats
    summary = {
      queries: { total: 1200, blocked: 300, percent_blocked: 25.0, unique_domains: 80 },
      clients: { active: 7 },
      gravity: { domains_being_blocked: 150_000 }
    }
    stub_api('/api/stats/summary', summary)

    text = text_of(GetSummaryTool.call)

    assert_match(/Total queries today:\s+1200/, text)
    assert_match(/Percent blocked:\s+25.0%/, text)
    assert_match(/Active clients:\s+7/, text)
    assert_match(/Gravity list size:\s+150000/, text)
  end

  def test_get_queries_caps_the_limit_and_flags_blocked_queries
    queries = [
      { domain: 'ads.example.com', status: 'GRAVITY', client: { ip: '10.0.0.5', name: 'laptop' } },
      { domain: 'example.org', status: 'FORWARDED', client: { ip: '10.0.0.6', name: nil } }
    ]
    stub_api('/api/queries', { queries: queries }, query: { length: '100' })

    text = text_of(GetQueriesTool.call(limit: 500))

    assert_match(/🚫 ads\.example\.com.*client: laptop/, text)
    assert_match(/✅ example\.org.*client: 10\.0\.0\.6/, text)
  end

  def test_get_top_domains_requests_permitted_and_blocked_separately
    stub_api('/api/stats/top_domains', { domains: [{ domain: 'example.org', count: 50 }] },
             query: { count: '5' })
    stub_api('/api/stats/top_domains', { domains: [{ domain: 'ads.example.com', count: 9 }] },
             query: { count: '5', blocked: 'true' })

    text = text_of(GetTopDomainsTool.call(limit: 5))

    assert_match(/Top 5 Queried Domains\n.*\n 1\. example\.org\s+50 queries/, text)
    assert_match(/Top 5 Blocked Domains\n.*\n 1\. ads\.example\.com\s+9 blocks/, text)
  end

  def test_get_blocking_status_shows_a_temporary_override
    stub_api('/api/dns/blocking', { blocking: false, timer: 120 })

    text = text_of(GetBlockingStatusTool.call)

    assert_match(/DISABLED/, text)
    assert_match(/expires in: 120s/, text)
  end

  def test_get_recent_blocked_shows_the_domain_name
    stub_api('/api/stats/recent_blocked', { blocked: ['ads.example.com'], took: 0.001 })

    text = text_of(GetRecentBlockedTool.call)

    assert_equal '🚫 Most recently blocked: ads.example.com', text
  end

  def test_list_domains_filters_by_type_and_kind_in_the_path
    domains = [{ domain: '(^|\\.)ads\\.example\\.com$', type: 'deny', kind: 'regex', enabled: true }]
    stub_api('/api/domains/deny/regex', { domains: domains })

    text = text_of(ListDomainsTool.call(type: 'deny_regex'))

    assert_match(/deny_regex \(1 total\)/, text)
    assert_match(%r{\[deny/regex\] \(\^\|\\\.\)ads}, text)
  end

  def test_list_domains_with_only_a_type_includes_every_kind
    stub_api('/api/domains/allow', { domains: [] })

    text = text_of(ListDomainsTool.call(type: 'allow'))

    assert_equal 'No domains found (type: allow).', text
  end

  def test_search_domain_reports_no_matches
    stub_api('/api/search/nothing.example.com', { search: { domains: [], gravity: [] } })

    text = text_of(SearchDomainTool.call(domain: 'nothing.example.com'))

    assert_match(/was not found on any Pi-hole list/, text)
  end

  def test_tools_return_an_error_response_instead_of_raising
    stub_api('/api/stats/summary', { error: { key: 'api_seats_exceeded', message: 'API seats exceeded' } },
             status: 429)

    response = GetSummaryTool.call

    assert_predicate response, :error?
    assert_match(/Error: API seats exceeded/, text_of(response))
  end

  def test_tools_report_an_unreachable_pihole_as_an_error
    stub_request(:post, "#{PIHOLE_TEST_URL}/api/auth").to_raise(SocketError.new('getaddrinfo failed'))

    response = GetVersionTool.call

    assert_predicate response, :error?
    assert_match(/Could not reach Pi-hole/, text_of(response))
  end
end
