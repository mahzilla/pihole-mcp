# frozen_string_literal: true

require 'mcp'

DOMAIN_TYPES = %w[allow deny allow_regex deny_regex allow_wildcard deny_wildcard].freeze

# List domains on allow/deny lists
class ListDomainsTool < MCP::Tool
  tool_name 'list_domains'
  description <<~DESC
    List domains currently on Pi-hole's allow or deny lists.
    Specify a type to filter: allow, deny, allow_regex, deny_regex,
    allow_wildcard, deny_wildcard. Leave blank to list all domains.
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
        description: 'Filter by list type: allow, deny, allow_regex, deny_regex, allow_wildcard, deny_wildcard',
        enum: DOMAIN_TYPES
      }
    }
  )

  def self.call(type: nil)
    data    = PIHOLE_CLIENT.list_domains(type: type)
    domains = data['domains'] || []

    if domains.empty?
      filter_note = type ? " (type: #{type})" : ''
      return MCP::Tool::Response.new([{ type: 'text', text: "No domains found#{filter_note}." }])
    end

    header = type ? "Domains — #{type}" : 'All Domains'
    rows   = domains.map do |d|
      flag    = d['enabled'] ? '✅' : '⏸️ '
      comment = d['comment'].to_s.empty? ? '' : "  # #{d['comment']}"
      "#{flag} [#{d['type']}] #{d['domain']}#{comment}"
    end

    text = "📋 #{header} (#{domains.size} total)\n#{'─' * 60}\n#{rows.join("\n")}"
    MCP::Tool::Response.new([{ type: 'text', text: text }])
  rescue PiholeClient::ApiError => e
    MCP::Tool::Response.new([{ type: 'text', text: "Error: #{e.message}" }], error: true)
  end
end
