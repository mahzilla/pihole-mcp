# frozen_string_literal: true

require "mcp"

# Search for a domain across all Pi-hole lists
class SearchDomainTool < MCP::Tool
  tool_name "search_domain"
  description <<~DESC
    Search for a domain across all Pi-hole lists (blocklists, allowlists, regex, wildcards).
    Useful for checking why a domain is being blocked or allowed, or checking if a domain
    is on any list.
  DESC

  annotations(title: "Search Domain", read_only_hint: true, destructive_hint: false, idempotent_hint: true)

  input_schema(
    properties: {
      domain: {
        type: "string",
        description: "Domain to search for (e.g. ads.example.com)"
      }
    },
    required: ["domain"]
  )

  def self.call(domain:)
    data    = PIHOLE_CLIENT.search_domain(domain)
    results = data["results"] || data["domains"] || []

    if results.empty?
      return MCP::Tool::Response.new([{ type: "text", text: "🔍 '#{domain}' was not found on any Pi-hole list." }])
    end

    rows = results.map do |r|
      list_type = r["type"]    || r["list_type"] || "unknown"
      list_kind = r["kind"]    || ""
      match     = r["domain"]  || r["match"]     || domain
      enabled   = r["enabled"] != false ? "✅" : "⏸️ "
      comment   = r["comment"].to_s.empty? ? "" : "  # #{r["comment"]}"
      "#{enabled} [#{[list_type, list_kind].reject(&:empty?).join("/")}] #{match}#{comment}"
    end

    text = "🔍 Search results for '#{domain}' (#{results.size} match#{"es" if results.size != 1})\n#{"─" * 60}\n#{rows.join("\n")}"
    MCP::Tool::Response.new([{ type: "text", text: text }])
  rescue PiholeClient::ApiError => e
    MCP::Tool::Response.new([{ type: "text", text: "Error: #{e.message}" }], is_error: true)
  end
end

# Get network gateway info
class GetGatewayTool < MCP::Tool
  tool_name "get_gateway"
  description "Get information about the network gateway as seen by Pi-hole."

  annotations(title: "Get Gateway", read_only_hint: true, destructive_hint: false, idempotent_hint: true)

  def self.call
    data = PIHOLE_CLIENT.gateway
    gw   = data["gateway"] || data

    if gw.empty?
      return MCP::Tool::Response.new([{ type: "text", text: "No gateway information available." }])
    end

    rows = gw.map { |k, v| "  #{k.to_s.ljust(20)} #{v}" }
    text = "🌐 Gateway\n#{"─" * 40}\n#{rows.join("\n")}"
    MCP::Tool::Response.new([{ type: "text", text: text }])
  rescue PiholeClient::ApiError => e
    MCP::Tool::Response.new([{ type: "text", text: "Error: #{e.message}" }], is_error: true)
  end
end

# Get network interfaces
class GetInterfacesTool < MCP::Tool
  tool_name "get_interfaces"
  description "Get information about the network interfaces on the Pi-hole host."

  annotations(title: "Get Interfaces", read_only_hint: true, destructive_hint: false, idempotent_hint: true)

  def self.call
    data       = PIHOLE_CLIENT.interfaces
    interfaces = data["interfaces"] || []

    if interfaces.empty?
      return MCP::Tool::Response.new([{ type: "text", text: "No interface information available." }])
    end

    rows = interfaces.map do |iface|
      name  = iface["name"]  || "unknown"
      ip4   = Array(iface["ipv4"]).map { |a| a["address"] || a }.join(", ")
      ip6   = Array(iface["ipv6"]).map { |a| a["address"] || a }.join(", ")
      mac   = iface["mac"]   || iface["hwaddr"] || "N/A"
      speed = iface["speed"] ? " #{iface["speed"]} Mbps" : ""
      up    = iface["is_up"] != false ? "UP" : "DOWN"

      lines = ["  #{name.ljust(12)} [#{up}]#{speed}  MAC: #{mac}"]
      lines << "    IPv4: #{ip4}" unless ip4.empty?
      lines << "    IPv6: #{ip6}" unless ip6.empty?
      lines.join("\n")
    end

    text = "🔌 Network Interfaces (#{interfaces.size})\n#{"─" * 50}\n#{rows.join("\n")}"
    MCP::Tool::Response.new([{ type: "text", text: text }])
  rescue PiholeClient::ApiError => e
    MCP::Tool::Response.new([{ type: "text", text: "Error: #{e.message}" }], is_error: true)
  end
end

# Get client suggestions
class GetClientSuggestionsTool < MCP::Tool
  tool_name "get_client_suggestions"
  description "Get a list of client (device) suggestions known to Pi-hole, including hostnames and IPs."

  annotations(title: "Get Client Suggestions", read_only_hint: true, destructive_hint: false, idempotent_hint: true)

  def self.call
    data    = PIHOLE_CLIENT.client_suggestions
    clients = data["clients"] || data["suggestions"] || []

    if clients.empty?
      return MCP::Tool::Response.new([{ type: "text", text: "No client suggestions available." }])
    end

    rows = clients.map do |c|
      ip   = c["ip"]   || c
      name = c["name"] || c["hostname"] || ""
      name.empty? ? "  #{ip}" : "  #{ip.ljust(20)} #{name}"
    end

    text = "💡 Client Suggestions (#{clients.size})\n#{"─" * 50}\n#{rows.join("\n")}"
    MCP::Tool::Response.new([{ type: "text", text: text }])
  rescue PiholeClient::ApiError => e
    MCP::Tool::Response.new([{ type: "text", text: "Error: #{e.message}" }], is_error: true)
  end
end
