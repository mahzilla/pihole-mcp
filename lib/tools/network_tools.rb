# frozen_string_literal: true

require "mcp"

# List network clients / devices
class GetNetworkDevicesTool < MCP::Tool
  tool_name "get_network_devices"
  description "Get all network devices (clients) Pi-hole has seen on the network, including hostnames, MAC addresses, and IP addresses."

  annotations(
    title: "Get Network Devices",
    read_only_hint: true,
    destructive_hint: false,
    idempotent_hint: true
  )

  def self.call(server_context:)
    client  = server_context[:pihole]
    data    = client.network_devices
    devices = data["devices"] || []

    if devices.empty?
      return MCP::Tool::Response.new([{ type: "text", text: "No network devices found." }])
    end

    rows = devices.map do |d|
      name  = Array(d["names"]).first || "unknown"
      ips   = Array(d["ips"]).join(", ")
      mac   = d["hwaddr"] || "N/A"
      "#{name.ljust(30)} #{ips.ljust(20)} MAC: #{mac}"
    end

    text = "🌐 Network Devices (#{devices.size})\n#{"─" * 70}\n#{rows.join("\n")}"
    MCP::Tool::Response.new([{ type: "text", text: text }])
  rescue PiholeClient::ApiError => e
    MCP::Tool::Response.new([{ type: "text", text: "Error: #{e.message}" }], is_error: true)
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

  def self.call(server_context:)
    client = server_context[:pihole]
    data   = client.dhcp_leases
    leases = data["leases"] || []

    if leases.empty?
      return MCP::Tool::Response.new([{ type: "text", text: "No DHCP leases found (DHCP may not be managed by Pi-hole)." }])
    end

    rows = leases.map do |l|
      "#{l["ip"]&.ljust(18)} #{l["name"]&.ljust(25)} MAC: #{l["hwaddr"]}"
    end

    text = "📡 DHCP Leases (#{leases.size})\n#{"─" * 60}\n#{rows.join("\n")}"
    MCP::Tool::Response.new([{ type: "text", text: text }])
  rescue PiholeClient::ApiError => e
    MCP::Tool::Response.new([{ type: "text", text: "Error: #{e.message}" }], is_error: true)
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

  def self.call(type: nil, server_context:)
    client = server_context[:pihole]
    data   = client.lists(type: type)
    lists  = data["lists"] || []

    if lists.empty?
      return MCP::Tool::Response.new([{ type: "text", text: "No subscription lists found." }])
    end

    rows = lists.map do |l|
      flag    = l["enabled"] ? "✅" : "⏸️ "
      comment = l["comment"].to_s.empty? ? "" : "  # #{l["comment"]}"
      "#{flag} [#{l["type"]&.ljust(5)}] #{l["address"]}#{comment}"
    end

    text = "📚 Subscription Lists (#{lists.size})\n#{"─" * 80}\n#{rows.join("\n")}"
    MCP::Tool::Response.new([{ type: "text", text: text }])
  rescue PiholeClient::ApiError => e
    MCP::Tool::Response.new([{ type: "text", text: "Error: #{e.message}" }], is_error: true)
  end
end

# Add a subscription list
class AddListTool < MCP::Tool
  tool_name "add_list"
  description "Add a new subscription blocklist or allowlist URL to Pi-hole. Run update_gravity after adding to apply changes."

  annotations(
    title: "Add Subscription List",
    read_only_hint: false,
    destructive_hint: false,
    idempotent_hint: false
  )

  input_schema(
    properties: {
      address: {
        type: "string",
        description: "URL of the list (e.g. https://somehost.com/list.txt)"
      },
      type: {
        type: "string",
        description: "List type: block (default) or allow",
        enum: %w[block allow],
        default: "block"
      },
      comment: {
        type: "string",
        description: "Optional comment/note"
      }
    },
    required: ["address"]
  )

  def self.call(address:, type: "block", comment: "Added via MCP", server_context:)
    client = server_context[:pihole]
    client.add_list(address: address, type: type, comment: comment)

    MCP::Tool::Response.new([{ type: "text", text: "✅ Added #{type}list: #{address}\nRun update_gravity to apply." }])
  rescue PiholeClient::ApiError => e
    MCP::Tool::Response.new([{ type: "text", text: "Error: #{e.message}" }], is_error: true)
  end
end

# Trigger gravity update
class UpdateGravityTool < MCP::Tool
  tool_name "update_gravity"
  description "Trigger a Pi-hole gravity update to download and refresh all subscription block/allow lists. This may take a minute or more to complete."

  annotations(
    title: "Update Gravity",
    read_only_hint: false,
    destructive_hint: false,
    idempotent_hint: true
  )

  def self.call(server_context:)
    client = server_context[:pihole]
    data   = client.gravity_update

    msg = data["message"] || "Gravity update triggered successfully."
    MCP::Tool::Response.new([{ type: "text", text: "🌌 #{msg}" }])
  rescue PiholeClient::ApiError => e
    MCP::Tool::Response.new([{ type: "text", text: "Error: #{e.message}" }], is_error: true)
  end
end
