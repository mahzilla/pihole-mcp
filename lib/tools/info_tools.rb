# frozen_string_literal: true

require "mcp"

class GetRecentBlockedTool < MCP::Tool
  tool_name "get_recent_blocked"
  description "Get the most recently blocked domain by Pi-hole."
  annotations(title: "Get Recently Blocked", read_only_hint: true, destructive_hint: false, idempotent_hint: true)

  def self.call
    data   = PIHOLE_CLIENT.recent_blocked
    domain = data["domain"] || data.values.first
    MCP::Tool::Response.new([{ type: "text", text: "🚫 Most recently blocked: #{domain || "none"}" }])
  rescue PiholeClient::ApiError => e
    MCP::Tool::Response.new([{ type: "text", text: "Error: #{e.message}" }], is_error: true)
  end
end

class GetUpstreamsTool < MCP::Tool
  tool_name "get_upstreams"
  description "Get metrics about Pi-hole's upstream DNS destinations — which servers are being used and how often."
  annotations(title: "Get Upstream DNS Stats", read_only_hint: true, destructive_hint: false, idempotent_hint: true)

  def self.call
    data      = PIHOLE_CLIENT.upstreams
    upstreams = data["upstreams"] || []
    return MCP::Tool::Response.new([{ type: "text", text: "No upstream data available." }]) if upstreams.empty?

    rows = upstreams.map do |u|
      name  = u["name"] || u["ip"] || "unknown"
      ip    = u["ip"] || ""
      label = (name == ip || name.empty?) ? ip : "#{name} (#{ip})"
      pct   = u["percentage"] ? " — #{u["percentage"].round(1)}%" : ""
      cnt   = u["count"] ? " #{u["count"]} queries" : ""
      "  #{label.ljust(45)}#{cnt}#{pct}"
    end
    MCP::Tool::Response.new([{ type: "text", text: "🌐 Upstream DNS Servers\n#{"─"*60}\n#{rows.join("\n")}" }])
  rescue PiholeClient::ApiError => e
    MCP::Tool::Response.new([{ type: "text", text: "Error: #{e.message}" }], is_error: true)
  end
end

class GetQueryTypesTool < MCP::Tool
  tool_name "get_query_types"
  description "Get a breakdown of DNS query types (A, AAAA, MX, CNAME, etc.) processed by Pi-hole."
  annotations(title: "Get Query Types", read_only_hint: true, destructive_hint: false, idempotent_hint: true)

  def self.call
    data  = PIHOLE_CLIENT.query_types
    types = data["querytypes"] || data["types"] || {}
    return MCP::Tool::Response.new([{ type: "text", text: "No query type data available." }]) if types.empty?

    rows = types.map { |type, count| "  #{type.ljust(12)} #{count}" }
    MCP::Tool::Response.new([{ type: "text", text: "📊 Query Types\n#{"─"*30}\n#{rows.join("\n")}" }])
  rescue PiholeClient::ApiError => e
    MCP::Tool::Response.new([{ type: "text", text: "Error: #{e.message}" }], is_error: true)
  end
end

class GetHistoryTool < MCP::Tool
  tool_name "get_history"
  description "Get Pi-hole activity graph data showing total queries and blocks over the last 24 hours."
  annotations(title: "Get Activity History", read_only_hint: true, destructive_hint: false, idempotent_hint: true)

  def self.call
    data    = PIHOLE_CLIENT.history
    history = data["history"] || []
    return MCP::Tool::Response.new([{ type: "text", text: "No history data available." }]) if history.empty?

    total_queries = history.sum { |p| p["total"]   || 0 }
    total_blocked = history.sum { |p| p["blocked"] || 0 }
    pct           = total_queries > 0 ? (total_blocked.to_f / total_queries * 100).round(1) : 0

    recent = history.last(12)
    rows = recent.map do |point|
      time    = point["timestamp"] ? Time.at(point["timestamp"]).strftime("%H:%M") : "?"
      total   = point["total"]   || 0
      blocked = point["blocked"] || 0
      bar     = "█" * [((blocked.to_f / [total, 1].max) * 20).round, 20].min
      "  #{time}  total: #{total.to_s.rjust(5)}  blocked: #{blocked.to_s.rjust(4)}  #{bar}"
    end

    text = "📈 Activity History (24h)\n#{"─"*60}\n  Total: #{total_queries} queries, #{total_blocked} blocked (#{pct}%)\n\n#{rows.join("\n")}"
    MCP::Tool::Response.new([{ type: "text", text: text }])
  rescue PiholeClient::ApiError => e
    MCP::Tool::Response.new([{ type: "text", text: "Error: #{e.message}" }], is_error: true)
  end
end

class GetSystemInfoTool < MCP::Tool
  tool_name "get_system_info"
  description "Get system information about the Pi-hole host: CPU load, memory, disk usage, and uptime."
  annotations(title: "Get System Info", read_only_hint: true, destructive_hint: false, idempotent_hint: true)

  def self.call
    data   = PIHOLE_CLIENT.system_info
    system = data["system"] || data
    cpu    = system["cpu"]    || {}
    mem    = system["memory"] || {}
    disk   = system["disk"]   || {}
    uptime = system["uptime"]

    uptime_str = if uptime
      "#{uptime / 86400}d #{(uptime % 86400) / 3600}h #{(uptime % 3600) / 60}m"
    else
      "N/A"
    end

    text = <<~TEXT
      🖥️  System Information
      #{"─"*40}
      Uptime:   #{uptime_str}
      CPU load: #{cpu["load"] || cpu["percent"] || "N/A"}
      Memory:   #{mem["used_str"] || mem["used"] || "N/A"} / #{mem["total_str"] || mem["total"] || "N/A"}
      Disk:     #{disk["used_str"] || disk["used"] || "N/A"} / #{disk["total_str"] || disk["total"] || "N/A"}
    TEXT
    MCP::Tool::Response.new([{ type: "text", text: text }])
  rescue PiholeClient::ApiError => e
    MCP::Tool::Response.new([{ type: "text", text: "Error: #{e.message}" }], is_error: true)
  end
end

class GetVersionTool < MCP::Tool
  tool_name "get_version"
  description "Get version information for Pi-hole, FTL, and the web interface. Also shows if updates are available."
  annotations(title: "Get Version Info", read_only_hint: true, destructive_hint: false, idempotent_hint: true)

  def self.call
    data = PIHOLE_CLIENT.version
    rows = data.filter_map do |component, info|
      next unless info.is_a?(Hash)
      ver    = info["version"] || info["local"] || "N/A"
      latest = info["latest"]
      update = latest && ver != latest ? " ⬆️  (#{latest} available)" : ""
      "  #{component.ljust(12)} #{ver}#{update}"
    end
    MCP::Tool::Response.new([{ type: "text", text: "🔖 Pi-hole Versions\n#{"─"*40}\n#{rows.join("\n")}" }])
  rescue PiholeClient::ApiError => e
    MCP::Tool::Response.new([{ type: "text", text: "Error: #{e.message}" }], is_error: true)
  end
end

class GetSensorsTool < MCP::Tool
  tool_name "get_sensors"
  description "Get hardware sensor readings from the Pi-hole host, such as CPU temperature."
  annotations(title: "Get Sensors", read_only_hint: true, destructive_hint: false, idempotent_hint: true)

  def self.call
    data    = PIHOLE_CLIENT.sensors
    sensors = data["sensors"] || data
    if sensors.empty?
      return MCP::Tool::Response.new([{ type: "text", text: "No sensor data available (may not be supported on this hardware)." }])
    end
    rows = sensors.filter_map { |name, value| "  #{name.ljust(25)} #{value}" if value }
    MCP::Tool::Response.new([{ type: "text", text: "🌡️  Sensors\n#{"─"*40}\n#{rows.join("\n")}" }])
  rescue PiholeClient::ApiError => e
    MCP::Tool::Response.new([{ type: "text", text: "Error: #{e.message}" }], is_error: true)
  end
end

class GetDiagnosisMessagesTool < MCP::Tool
  tool_name "get_diagnosis_messages"
  description "Get Pi-hole diagnosis messages and warnings — useful for spotting configuration issues or errors."
  annotations(title: "Get Diagnosis Messages", read_only_hint: true, destructive_hint: false, idempotent_hint: true)

  def self.call
    data     = PIHOLE_CLIENT.diagnosis_messages
    messages = data["messages"] || []
    return MCP::Tool::Response.new([{ type: "text", text: "✅ No diagnosis messages — Pi-hole looks healthy!" }]) if messages.empty?

    rows = messages.map do |m|
      icon = case (m["level"] || "info").downcase
             when "error"   then "🔴"
             when "warning" then "⚠️ "
             else                "ℹ️ "
             end
      hint = m["hint"] ? "\n     #{m["hint"]}" : ""
      "#{icon} [#{(m["level"] || "INFO").upcase}] #{m["message"]}#{hint}"
    end
    MCP::Tool::Response.new([{ type: "text", text: "🩺 Diagnosis Messages (#{messages.size})\n#{"─"*60}\n#{rows.join("\n\n")}" }])
  rescue PiholeClient::ApiError => e
    MCP::Tool::Response.new([{ type: "text", text: "Error: #{e.message}" }], is_error: true)
  end
end

class SearchDomainTool < MCP::Tool
  tool_name "search_domain"
  description "Search for a domain across all Pi-hole lists (allow, deny, gravity, regex) to see if and why it is blocked or allowed."
  annotations(title: "Search Domain", read_only_hint: true, destructive_hint: false, idempotent_hint: true)

  input_schema(
    properties: { domain: { type: "string", description: "Domain to search for (e.g. ads.example.com)" } },
    required: ["domain"]
  )

  def self.call(domain:)
    data    = PIHOLE_CLIENT.search_domain(domain)
    results = data["results"] || data["domains"] || []
    return MCP::Tool::Response.new([{ type: "text", text: "🔍 '#{domain}' — not found in any Pi-hole list." }]) if results.empty?

    rows = results.map do |r|
      list    = r["list"]  || r["type"] || "unknown"
      kind    = r["kind"]  || ""
      enabled = r["enabled"] != false ? "✅" : "⏸️ "
      match   = r["domain"] || r["match"] || domain
      "#{enabled} [#{[list, kind].reject(&:empty?).join("/")}] #{match}"
    end
    text = "🔍 Search results for '#{domain}' (#{results.size} match#{results.size != 1 ? "es" : ""})\n#{"─"*60}\n#{rows.join("\n")}"
    MCP::Tool::Response.new([{ type: "text", text: text }])
  rescue PiholeClient::ApiError => e
    MCP::Tool::Response.new([{ type: "text", text: "Error: #{e.message}" }], is_error: true)
  end
end

class GetGatewayTool < MCP::Tool
  tool_name "get_gateway"
  description "Get information about the network gateway as seen by Pi-hole."
  annotations(title: "Get Gateway Info", read_only_hint: true, destructive_hint: false, idempotent_hint: true)

  def self.call
    data = PIHOLE_CLIENT.gateway
    gw   = data["gateway"] || data
    rows = gw.filter_map { |k, v| "  #{k.ljust(20)} #{v}" if v }
    MCP::Tool::Response.new([{ type: "text", text: "🔀 Gateway\n#{"─"*40}\n#{rows.join("\n")}" }])
  rescue PiholeClient::ApiError => e
    MCP::Tool::Response.new([{ type: "text", text: "Error: #{e.message}" }], is_error: true)
  end
end

class GetInterfacesTool < MCP::Tool
  tool_name "get_interfaces"
  description "Get information about the network interfaces on the Pi-hole host."
  annotations(title: "Get Network Interfaces", read_only_hint: true, destructive_hint: false, idempotent_hint: true)

  def self.call
    data       = PIHOLE_CLIENT.interfaces
    interfaces = data["interfaces"] || []
    return MCP::Tool::Response.new([{ type: "text", text: "No interface data available." }]) if interfaces.empty?

    rows = interfaces.map do |iface|
      name = iface["name"] || "?"
      ips  = Array(iface["ipv4"]).map { |i| i["address"] || i }.join(", ")
      mac  = iface["mac"] || ""
      "  #{name.ljust(12)} #{ips.ljust(20)} #{mac}"
    end
    MCP::Tool::Response.new([{ type: "text", text: "🔌 Network Interfaces\n#{"─"*60}\n#{rows.join("\n")}" }])
  rescue PiholeClient::ApiError => e
    MCP::Tool::Response.new([{ type: "text", text: "Error: #{e.message}" }], is_error: true)
  end
end

class GetClientSuggestionsTool < MCP::Tool
  tool_name "get_client_suggestions"
  description "Get a list of client/device suggestions based on what Pi-hole has seen on the network."
  annotations(title: "Get Client Suggestions", read_only_hint: true, destructive_hint: false, idempotent_hint: true)

  def self.call
    data        = PIHOLE_CLIENT.client_suggestions
    suggestions = data["suggestions"] || data["clients"] || []
    return MCP::Tool::Response.new([{ type: "text", text: "No client suggestions available." }]) if suggestions.empty?

    rows = suggestions.map do |c|
      ip   = c["ip"]   || c
      name = c["name"] || ""
      name.empty? ? "  #{ip}" : "  #{ip.to_s.ljust(20)} #{name}"
    end
    MCP::Tool::Response.new([{ type: "text", text: "💡 Client Suggestions (#{suggestions.size})\n#{"─"*50}\n#{rows.join("\n")}" }])
  rescue PiholeClient::ApiError => e
    MCP::Tool::Response.new([{ type: "text", text: "Error: #{e.message}" }], is_error: true)
  end
end
