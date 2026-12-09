# frozen_string_literal: true

require 'mcp'

# Filter name => [type, kind] for Pi-hole v6's /api/domains/{type}/{kind}.
# A nil kind means both exact and regex entries. Wildcard entries are
# stored as regex in v6, so they show up under the regex filters.
DOMAIN_FILTERS = {
  'allow' => ['allow', nil],
  'deny' => ['deny', nil],
  'allow_exact' => %w[allow exact],
  'deny_exact' => %w[deny exact],
  'allow_regex' => %w[allow regex],
  'deny_regex' => %w[deny regex]
}.freeze

# List domains on allow/deny lists
class ListDomainsTool < MCP::Tool
  tool_name 'list_domains'
  description <<~DESC
    List domains on Pi-hole's allow or deny lists. Filter with type:
    allow or deny (exact and regex entries), allow_exact, deny_exact,
    allow_regex, or deny_regex. Wildcard entries are regex entries.
    Leave type blank to list all domains.
  DESC

  annotations(
    title: 'List Domains',
    read_only_hint: true,
    destructive_hint: false,
    idempotent_hint: true
  )

  input_schema(
    properties: {
      type: {
        type: 'string',
        description: 'Filter: allow, deny, allow_exact, deny_exact, allow_regex, deny_regex',
        enum: DOMAIN_FILTERS.keys
      }
    }
  )

  def self.call(type: nil)
    list_type, kind = DOMAIN_FILTERS[type]
    data    = PIHOLE_CLIENT.list_domains(type: list_type, kind: kind)
    domains = data['domains'] || []

    if domains.empty?
      filter_note = type ? " (type: #{type})" : ''
      return MCP::Tool::Response.new([{ type: 'text', text: "No domains found#{filter_note}." }])
    end

    header = type ? "Domains — #{type}" : 'All Domains'
    rows   = domains.map do |d|
      flag    = d['enabled'] ? '✅' : '⏸️ '
      comment = d['comment'].to_s.empty? ? '' : "  # #{d['comment']}"
      label   = [d['type'], d['kind']].compact.join('/')
      "#{flag} [#{label}] #{d['domain']}#{comment}"
    end

    text = "📋 #{header} (#{domains.size} total)\n#{'─' * 60}\n#{rows.join("\n")}"
    MCP::Tool::Response.new([{ type: 'text', text: text }])
  rescue PiholeClient::ApiError => e
    MCP::Tool::Response.new([{ type: 'text', text: "Error: #{e.message}" }], error: true)
  end
end
