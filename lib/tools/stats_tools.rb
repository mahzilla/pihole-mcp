# frozen_string_literal: true

require 'mcp'

# Returns a summary of Pi-hole statistics
class GetSummaryTool < MCP::Tool
  tool_name 'get_summary'
  description <<~DESC
    Get a summary of Pi-hole statistics including total queries, blocked queries,
    percentage blocked, gravity list size, and current blocking status.
  DESC

  annotations(
    title: 'Get Pi-hole Summary',
    read_only_hint: true,
    destructive_hint: false,
    idempotent_hint: true
  )

  def self.call
    data = PIHOLE_CLIENT.summary

    stats   = data['queries'] || {}
    clients = data['clients'] || {}
    gravity = data['gravity'] || {}

    text = <<~TEXT
      📊 Pi-hole Summary
      ─────────────────────────────
      Total queries today:   #{stats['total']          || 'N/A'}
      Blocked queries:       #{stats['blocked']        || 'N/A'}
      Percent blocked:       #{stats['percent_blocked']&.then { |v| "#{v.round(2)}%" } || 'N/A'}
      Unique domains:        #{stats['unique_domains'] || 'N/A'}
      Active clients:        #{clients['active']       || 'N/A'}

      Gravity list size:     #{gravity['domains_being_blocked'] || 'N/A'}
    TEXT

    MCP::Tool::Response.new([{ type: 'text', text: text }])
  rescue PiholeClient::ApiError => e
    MCP::Tool::Response.new([{ type: 'text', text: "Error: #{e.message}#{" (#{e.key})" if e.key}" }], error: true)
  end
end

# Query statuses that mean Pi-hole blocked the request.
BLOCKED_QUERY_STATUSES = %w[GRAVITY DENYLIST REGEX GRAVITY_CNAME REGEX_CNAME DENYLIST_CNAME
                            EXTERNAL_BLOCKED_IP EXTERNAL_BLOCKED_NULL EXTERNAL_BLOCKED_NXRA
                            EXTERNAL_BLOCKED_EDE15 SPECIAL_DOMAIN].freeze

# Returns recent DNS query logs
class GetQueriesTool < MCP::Tool
  tool_name 'get_queries'
  description 'Get the most recent DNS queries processed by Pi-hole.'

  annotations(
    title: 'Get Recent Queries',
    read_only_hint: true,
    destructive_hint: false,
    idempotent_hint: true
  )

  input_schema(
    properties: {
      limit: {
        type: 'integer',
        description: 'Number of recent queries to return (default: 20, max: 100)',
        default: 20
      }
    }
  )

  def self.call(limit: 20)
    limit  = limit.to_i.clamp(1, 100)
    data   = PIHOLE_CLIENT.queries(limit: limit)

    queries = data['queries'] || []
    return MCP::Tool::Response.new([{ type: 'text', text: 'No recent queries found.' }]) if queries.empty?

    rows = queries.map do |q|
      status = q['status'] || 'unknown'
      flag   = BLOCKED_QUERY_STATUSES.include?(status) ? '🚫' : '✅'
      client = q['client']
      source = client.is_a?(Hash) ? [client['name'], client['ip']].find { |v| !v.to_s.empty? } : client
      "#{flag} #{q['domain']&.ljust(50)} #{status.ljust(20)} client: #{source}"
    end

    text = "🔍 Last #{queries.size} DNS Queries\n#{'─' * 80}\n#{rows.join("\n")}"
    MCP::Tool::Response.new([{ type: 'text', text: text }])
  rescue PiholeClient::ApiError => e
    MCP::Tool::Response.new([{ type: 'text', text: "Error: #{e.message}" }], error: true)
  end
end

# Returns top blocked and permitted domains
class GetTopDomainsTool < MCP::Tool
  tool_name 'get_top_domains'
  description 'Get the top queried and top blocked domains on the network.'

  annotations(
    title: 'Get Top Domains',
    read_only_hint: true,
    destructive_hint: false,
    idempotent_hint: true
  )

  input_schema(
    properties: {
      limit: {
        type: 'integer',
        description: 'Number of top domains to return (default: 10)',
        default: 10
      }
    }
  )

  def self.call(limit: 10)
    limit          = limit.to_i.clamp(1, 50)
    permitted_data = PIHOLE_CLIENT.top_domains(limit: limit)
    blocked_data   = PIHOLE_CLIENT.top_blocked_domains(limit: limit)

    permitted = permitted_data['domains'] || permitted_data['top_domains'] || []
    blocked   = blocked_data['domains']   || blocked_data['top_domains']   || []

    text  = "🏆 Top #{limit} Queried Domains\n#{'─' * 40}\n"
    text += if permitted.empty?
              '  (none)'
            else
              permitted.map.with_index(1) do |d, i|
                "#{i.to_s.rjust(2)}. #{d['domain']&.ljust(45)} #{d['count']} queries"
              end.join("\n")
            end
    text += "\n\n🚫 Top #{limit} Blocked Domains\n#{'─' * 40}\n"
    text += if blocked.empty?
              '  (none)'
            else
              blocked.map.with_index(1) do |d, i|
                "#{i.to_s.rjust(2)}. #{d['domain']&.ljust(45)} #{d['count']} blocks"
              end.join("\n")
            end

    MCP::Tool::Response.new([{ type: 'text', text: text }])
  rescue PiholeClient::ApiError => e
    MCP::Tool::Response.new([{ type: 'text', text: "Error: #{e.message}" }], error: true)
  end
end

# Returns top clients
class GetTopClientsTool < MCP::Tool
  tool_name 'get_top_clients'
  description 'Get the top clients (devices) making DNS queries through Pi-hole.'

  annotations(
    title: 'Get Top Clients',
    read_only_hint: true,
    destructive_hint: false,
    idempotent_hint: true
  )

  input_schema(
    properties: {
      limit: {
        type: 'integer',
        description: 'Number of top clients to return (default: 10)',
        default: 10
      }
    }
  )

  def self.call(limit: 10)
    limit  = limit.to_i.clamp(1, 50)
    data   = PIHOLE_CLIENT.top_clients(limit: limit)

    clients = data['top_sources'] || data['clients'] || []
    return MCP::Tool::Response.new([{ type: 'text', text: 'No client data available.' }]) if clients.empty?

    rows = clients.map.with_index(1) do |c, i|
      ip    = c['ip'] || 'unknown'
      name  = c['name'].to_s
      label = name.empty? || name == ip ? ip : "#{name} (#{ip})"
      "#{i.to_s.rjust(2)}. #{label.ljust(50)} #{c['count']} queries"
    end

    text = "💻 Top #{clients.size} Clients\n#{'─' * 70}\n#{rows.join("\n")}"
    MCP::Tool::Response.new([{ type: 'text', text: text }])
  rescue PiholeClient::ApiError => e
    MCP::Tool::Response.new([{ type: 'text', text: "Error: #{e.message}" }], error: true)
  end
end
