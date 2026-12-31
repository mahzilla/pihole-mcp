# frozen_string_literal: true

require 'mcp'

# Search for a domain across all Pi-hole lists
class SearchDomainTool < MCP::Tool
  tool_name 'search_domain'
  description <<~DESC
    Search for a domain across all Pi-hole lists (blocklists, allowlists, regex, wildcards).
    Useful for checking why a domain is being blocked or allowed, or checking if a domain
    is on any list.
  DESC

  annotations(title: 'Search Domain', read_only_hint: true, destructive_hint: false, idempotent_hint: true)

  input_schema(
    properties: {
      domain: {
        type: 'string',
        description: 'Domain to search for (e.g. ads.example.com)'
      }
    },
    required: ['domain']
  )

  def self.call(domain:)
    search   = PIHOLE_CLIENT.search_domain(domain)['search'] || {}
    domains  = search['domains'] || []
    gravity  = search['gravity'] || []
    results  = domains + gravity

    if results.empty?
      return MCP::Tool::Response.new([{ type: 'text', text: "🔍 '#{domain}' was not found on any Pi-hole list." }])
    end

    rows = results.map do |r|
      kind    = r['kind'] || (r.key?('address') ? 'gravity' : 'unknown')
      match   = r['domain'] || domain
      enabled = r['enabled'] == false ? '⏸️ ' : '✅'
      source  = r['address'] ? "  (#{r['address']})" : ''
      comment = r['comment'].to_s.empty? ? '' : "  # #{r['comment']}"
      "#{enabled} [#{r['type'] || 'unknown'}/#{kind}] #{match}#{source}#{comment}"
    end

    matches = "#{results.size} match#{'es' if results.size != 1}"
    text = "🔍 Search results for '#{domain}' (#{matches})\n#{'─' * 60}\n#{rows.join("\n")}"
    MCP::Tool::Response.new([{ type: 'text', text: text }])
  rescue PiholeClient::ApiError => e
    MCP::Tool::Response.new([{ type: 'text', text: "Error: #{e.message}" }], error: true)
  end
end

# Get network gateway info
class GetGatewayTool < MCP::Tool
  tool_name 'get_gateway'
  description 'Get information about the network gateway as seen by Pi-hole.'

  annotations(title: 'Get Gateway', read_only_hint: true, destructive_hint: false, idempotent_hint: true)

  def self.call
    routes = PIHOLE_CLIENT.gateway['gateway'] || []

    return MCP::Tool::Response.new([{ type: 'text', text: 'No gateway information available.' }]) if routes.empty?

    rows = routes.map do |r|
      local = Array(r['local']).join(', ')
      "  #{r['interface'].to_s.ljust(10)} [#{r['family']}]  #{r['address']}  (local: #{local})"
    end
    text = "🌐 Gateway\n#{'─' * 40}\n#{rows.join("\n")}"
    MCP::Tool::Response.new([{ type: 'text', text: text }])
  rescue PiholeClient::ApiError => e
    MCP::Tool::Response.new([{ type: 'text', text: "Error: #{e.message}" }], error: true)
  end
end

# Get network interfaces
class GetInterfacesTool < MCP::Tool
  tool_name 'get_interfaces'
  description 'Get information about the network interfaces on the Pi-hole host.'

  annotations(title: 'Get Interfaces', read_only_hint: true, destructive_hint: false, idempotent_hint: true)

  def self.call
    data       = PIHOLE_CLIENT.interfaces
    interfaces = data['interfaces'] || []

    return MCP::Tool::Response.new([{ type: 'text', text: 'No interface information available.' }]) if interfaces.empty?

    rows = interfaces.map do |iface|
      name      = iface['name'] || 'unknown'
      addresses = Array(iface['addresses'])
      ip4       = addresses.select { |a| a['family'] == 'inet' }.map { |a| a['address'] }.join(', ')
      ip6       = addresses.select { |a| a['family'] == 'inet6' }.map { |a| a['address'] }.join(', ')
      mac       = iface['address'] || 'N/A'
      speed     = iface['speed'] ? " #{iface['speed']} Mbps" : ''
      # Not always up or down: the loopback interface reports "unknown".
      state     = (iface['state'] || 'unknown').upcase

      lines = ["  #{name.ljust(12)} [#{state}]#{speed}  MAC: #{mac}"]
      lines << "    IPv4: #{ip4}" unless ip4.empty?
      lines << "    IPv6: #{ip6}" unless ip6.empty?
      lines.join("\n")
    end

    text = "🔌 Network Interfaces (#{interfaces.size})\n#{'─' * 50}\n#{rows.join("\n")}"
    MCP::Tool::Response.new([{ type: 'text', text: text }])
  rescue PiholeClient::ApiError => e
    MCP::Tool::Response.new([{ type: 'text', text: "Error: #{e.message}" }], error: true)
  end
end

# Get client suggestions
class GetClientSuggestionsTool < MCP::Tool
  tool_name 'get_client_suggestions'
  description 'Get a list of client (device) suggestions known to Pi-hole, including hostnames and IPs.'

  annotations(title: 'Get Client Suggestions', read_only_hint: true, destructive_hint: false, idempotent_hint: true)

  def self.call
    clients = PIHOLE_CLIENT.client_suggestions['clients'] || []

    return MCP::Tool::Response.new([{ type: 'text', text: 'No client suggestions available.' }]) if clients.empty?

    rows = clients.map do |c|
      ip   = Array(c['addresses']&.split(',')).first || 'unknown'
      name = c['names'].to_s.split(',').first || c['macVendor'] || ''
      name.empty? ? "  #{ip}" : "  #{ip.ljust(45)} #{name}"
    end

    text = "💡 Client Suggestions (#{clients.size})\n#{'─' * 60}\n#{rows.join("\n")}"
    MCP::Tool::Response.new([{ type: 'text', text: text }])
  rescue PiholeClient::ApiError => e
    MCP::Tool::Response.new([{ type: 'text', text: "Error: #{e.message}" }], error: true)
  end
end
