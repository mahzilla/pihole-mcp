# frozen_string_literal: true

require "mcp"

# List network clients / devices
class GetNetworkDevicesTool < MCP::Tool
  tool_name "get_network_devices"
  description "Get all network devices (clients) Pi-hole has seen on the network, " \
              "including hostnames, MAC addresses, and IP addresses."

  annotations(
    title: "Get Network Devices",
    read_only_hint: true,
    destructive_hint: false,
    idempotent_hint: true
  )

  def self.call
    data    = PIHOLE_CLIENT.network_devices
    devices = data["devices"] || []

    return MCP::Tool::Response.new([{ type: "text", text: "No network devices found." }]) if devices.empty?

    rows = devices.map do |d|
      ip_entries = Array(d["ips"])
      name = ip_entries.map { |i| i["name"] }.find { |n| n && !n.empty? } || "unknown"
      ips  = ip_entries.map { |i| i["ip"] }.join(", ")
      mac  = d["hwaddr"] || "N/A"
      "#{name.ljust(30)} #{ips.ljust(20)} MAC: #{mac}"
    end

    text = "🌐 Network Devices (#{devices.size})\n#{"─" * 70}\n#{rows.join("\n")}"
    MCP::Tool::Response.new([{ type: "text", text: text }])
  rescue PiholeClient::ApiError => e
    MCP::Tool::Response.new([{ type: "text", text: "Error: #{e.message}" }], error: true)
  end
end

# List DHCP leases
class GetDhcpLeasesTool < MCP::Tool
  tool_name "get_dhcp_leases"
  description "Get current DHCP leases managed by Pi-hole."

  annotations(
    title: "Get DHCP Leases",
    read_only_hint: true,
    destructive_hint: false,
    idempotent_hint: true
  )

  def self.call
    data   = PIHOLE_CLIENT.dhcp_leases
    leases = data["leases"] || []

    if leases.empty?
      return MCP::Tool::Response.new([{ type: "text",
                                        text: "No DHCP leases found (DHCP may not be managed by Pi-hole)." }])
    end

    rows = leases.map do |l|
      "#{l["ip"]&.ljust(18)} #{l["name"]&.ljust(25)} MAC: #{l["hwaddr"]}"
    end

    text = "📡 DHCP Leases (#{leases.size})\n#{"─" * 60}\n#{rows.join("\n")}"
    MCP::Tool::Response.new([{ type: "text", text: text }])
  rescue PiholeClient::ApiError => e
    MCP::Tool::Response.new([{ type: "text", text: "Error: #{e.message}" }], error: true)
  end
end

# List subscription block/allow lists (adlists)
class GetListsTool < MCP::Tool
  tool_name "get_lists"
  description "Get Pi-hole's subscription lists (adlists and allowlists URLs used by gravity)."

  annotations(
    title: "Get Subscription Lists",
    read_only_hint: true,
    destructive_hint: false,
    idempotent_hint: true
  )

  input_schema(
    properties: {
      type: {
        type: "string",
        description: "Filter by list type: block or allow (leave blank for all)",
        enum: %w[block allow]
      }
    }
  )

  def self.call(type: nil)
    data   = PIHOLE_CLIENT.lists(type: type)
    lists  = data["lists"] || []

    return MCP::Tool::Response.new([{ type: "text", text: "No subscription lists found." }]) if lists.empty?

    rows = lists.map do |l|
      flag    = l["enabled"] ? "✅" : "⏸️ "
      comment = l["comment"].to_s.empty? ? "" : "  # #{l["comment"]}"
      "#{flag} [#{l["type"]&.ljust(5)}] #{l["address"]}#{comment}"
    end

    text = "📚 Subscription Lists (#{lists.size})\n#{"─" * 80}\n#{rows.join("\n")}"
    MCP::Tool::Response.new([{ type: "text", text: text }])
  rescue PiholeClient::ApiError => e
    MCP::Tool::Response.new([{ type: "text", text: "Error: #{e.message}" }], error: true)
  end
end
