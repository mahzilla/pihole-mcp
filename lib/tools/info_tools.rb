# frozen_string_literal: true

require 'mcp'

class GetRecentBlockedTool < MCP::Tool
  tool_name 'get_recent_blocked'
  description 'Get the most recently blocked domain by Pi-hole.'
  annotations(title: 'Get Recently Blocked', read_only_hint: true, destructive_hint: false, idempotent_hint: true)

  def self.call
    data   = PIHOLE_CLIENT.recent_blocked
    domain = Array(data['blocked'] || data['domain']).first
    MCP::Tool::Response.new([{ type: 'text', text: "🚫 Most recently blocked: #{domain || 'none'}" }])
  rescue PiholeClient::ApiError => e
    MCP::Tool::Response.new([{ type: 'text', text: "Error: #{e.message}" }], error: true)
  end
end

class GetUpstreamsTool < MCP::Tool
  tool_name 'get_upstreams'
  description "Get metrics about Pi-hole's upstream DNS destinations — which servers are being used and how often."
  annotations(title: 'Get Upstream DNS Stats', read_only_hint: true, destructive_hint: false, idempotent_hint: true)

  def self.call
    data      = PIHOLE_CLIENT.upstreams
    upstreams = data['upstreams'] || []
    return MCP::Tool::Response.new([{ type: 'text', text: 'No upstream data available.' }]) if upstreams.empty?

    total = data['total_queries'].to_i
    rows = upstreams.map do |u|
      name  = u['name'] || u['ip'] || 'unknown'
      ip    = u['ip'] || ''
      label = name == ip || name.empty? ? ip : "#{name} (#{ip})"
      pct   = u['count'] && total.positive? ? " — #{(u['count'] * 100.0 / total).round(1)}%" : ''
      cnt   = u['count'] ? " #{u['count']} queries" : ''
      "  #{label.ljust(45)}#{cnt}#{pct}"
    end
    note = 'Percentages are of all queries, so they may not add up to 100%.'
    text = "🌐 Upstream DNS Servers\n#{'─' * 60}\n#{rows.join("\n")}\n\n#{note}"
    MCP::Tool::Response.new([{ type: 'text', text: text }])
  rescue PiholeClient::ApiError => e
    MCP::Tool::Response.new([{ type: 'text', text: "Error: #{e.message}" }], error: true)
  end
end

class GetQueryTypesTool < MCP::Tool
  tool_name 'get_query_types'
  description 'Get a breakdown of DNS query types (A, AAAA, MX, CNAME, etc.) processed by Pi-hole.'
  annotations(title: 'Get Query Types', read_only_hint: true, destructive_hint: false, idempotent_hint: true)

  def self.call
    data  = PIHOLE_CLIENT.query_types
    types = data['querytypes'] || data['types'] || {}
    return MCP::Tool::Response.new([{ type: 'text', text: 'No query type data available.' }]) if types.empty?

    rows = types.map { |type, count| "  #{type.ljust(12)} #{count}" }
    MCP::Tool::Response.new([{ type: 'text', text: "📊 Query Types\n#{'─' * 30}\n#{rows.join("\n")}" }])
  rescue PiholeClient::ApiError => e
    MCP::Tool::Response.new([{ type: 'text', text: "Error: #{e.message}" }], error: true)
  end
end

class GetHistoryTool < MCP::Tool
  tool_name 'get_history'
  description 'Get Pi-hole activity graph data showing total queries and blocks over the last 24 hours.'
  annotations(title: 'Get Activity History', read_only_hint: true, destructive_hint: false, idempotent_hint: true)

  def self.call
    data    = PIHOLE_CLIENT.history
    history = data['history'] || []
    return MCP::Tool::Response.new([{ type: 'text', text: 'No history data available.' }]) if history.empty?

    total_queries = history.sum { |p| p['total']   || 0 }
    total_blocked = history.sum { |p| p['blocked'] || 0 }
    pct           = total_queries.positive? ? (total_blocked.to_f / total_queries * 100).round(1) : 0

    recent = history.last(12)
    rows = recent.map do |point|
      time    = point['timestamp'] ? Time.at(point['timestamp']).strftime('%H:%M') : '?'
      total   = point['total']   || 0
      blocked = point['blocked'] || 0
      bar     = '█' * [((blocked.to_f / [total, 1].max) * 20).round, 20].min
      "  #{time}  total: #{total.to_s.rjust(5)}  blocked: #{blocked.to_s.rjust(4)}  #{bar}"
    end

    totals = "Total: #{total_queries} queries, #{total_blocked} blocked (#{pct}%)"
    text = "📈 Activity History (24h)\n#{'─' * 60}\n  #{totals}\n\n#{rows.join("\n")}"
    MCP::Tool::Response.new([{ type: 'text', text: text }])
  rescue PiholeClient::ApiError => e
    MCP::Tool::Response.new([{ type: 'text', text: "Error: #{e.message}" }], error: true)
  end
end

class GetSystemInfoTool < MCP::Tool
  tool_name 'get_system_info'
  description 'Get system information about the Pi-hole host: CPU load, memory, disk usage, and uptime.'
  annotations(title: 'Get System Info', read_only_hint: true, destructive_hint: false, idempotent_hint: true)

  def self.call
    data   = PIHOLE_CLIENT.system_info
    system = data['system'] || data
    cpu    = system['cpu']    || {}
    mem    = system['memory'] || {}
    ram    = mem['ram'] || {}
    uptime = system['uptime']

    uptime_str = if uptime
                   "#{uptime / 86_400}d #{(uptime % 86_400) / 3600}h #{(uptime % 3600) / 60}m"
                 else
                   'N/A'
                 end

    load1 = cpu.dig('load', 'percent', 0)
    load_str = load1 ? "#{load1.round(1)}% (1m avg)" : 'N/A'

    mem_str = if ram['used'] && ram['total']
                "#{ram['used']} / #{ram['total']} KB (#{ram['%used']&.round(1)}%)"
              else
                'N/A'
              end

    text = <<~TEXT
      🖥️  System Information
      #{'─' * 40}
      Uptime:   #{uptime_str}
      CPU load: #{load_str}
      Memory:   #{mem_str}
    TEXT
    MCP::Tool::Response.new([{ type: 'text', text: text }])
  rescue PiholeClient::ApiError => e
    MCP::Tool::Response.new([{ type: 'text', text: "Error: #{e.message}" }], error: true)
  end
end

class GetVersionTool < MCP::Tool
  tool_name 'get_version'
  description 'Get version information for Pi-hole, FTL, and the web interface. Also shows if updates are available.'
  annotations(title: 'Get Version Info', read_only_hint: true, destructive_hint: false, idempotent_hint: true)

  def self.call
    components = PIHOLE_CLIENT.version['version'] || {}
    rows = components.filter_map do |component, info|
      next unless info.is_a?(Hash)

      local, remote = info.values_at('local', 'remote').map { |v| version_of(v) }
      update = remote && local != remote ? " ⬆️  (#{remote} available)" : ''
      "  #{component.ljust(12)} #{local || 'N/A'}#{update}"
    end
    MCP::Tool::Response.new([{ type: 'text', text: "🔖 Pi-hole Versions\n#{'─' * 40}\n#{rows.join("\n")}" }])
  rescue PiholeClient::ApiError => e
    MCP::Tool::Response.new([{ type: 'text', text: "Error: #{e.message}" }], error: true)
  end

  # Docker versions are plain strings; the other components nest them.
  def self.version_of(value)
    value.is_a?(Hash) ? value['version'] : value
  end
  private_class_method :version_of
end

class GetSensorsTool < MCP::Tool
  tool_name 'get_sensors'
  description 'Get hardware sensor readings from the Pi-hole host, such as CPU temperature.'
  annotations(title: 'Get Sensors', read_only_hint: true, destructive_hint: false, idempotent_hint: true)

  def self.call
    sensors = PIHOLE_CLIENT.sensors.dig('sensors', 'list') || []
    if sensors.empty?
      return MCP::Tool::Response.new([{ type: 'text',
                                        text: 'No sensor data available (may not be supported on this hardware).' }])
    end

    rows = sensors.flat_map do |sensor|
      Array(sensor['temps']).map do |t|
        label = [sensor['name'], t['sensor'] || t['name']].compact.join(' / ')
        "  #{label.ljust(30)} #{t['value']}°C"
      end
    end
    MCP::Tool::Response.new([{ type: 'text', text: "🌡️  Sensors\n#{'─' * 40}\n#{rows.join("\n")}" }])
  rescue PiholeClient::ApiError => e
    MCP::Tool::Response.new([{ type: 'text', text: "Error: #{e.message}" }], error: true)
  end
end

class GetDiagnosisMessagesTool < MCP::Tool
  # Pi-hole reports a category in "type" and no severity, so which icon each
  # category gets is our own judgment.
  TYPE_ICONS = {
    'DNSMASQ_CONFIG' => '🔴',
    'GRAVITY_RESTORED' => 'ℹ️ '
  }.freeze

  tool_name 'get_diagnosis_messages'
  description 'Get Pi-hole diagnosis messages and warnings — useful for spotting configuration issues or errors.'
  annotations(title: 'Get Diagnosis Messages', read_only_hint: true, destructive_hint: false, idempotent_hint: true)

  def self.call
    data     = PIHOLE_CLIENT.diagnosis_messages
    messages = data['messages'] || []
    if messages.empty?
      return MCP::Tool::Response.new([{ type: 'text',
                                        text: '✅ No diagnosis messages — Pi-hole looks healthy!' }])
    end

    rows = messages.map do |m|
      type = m['type'] || 'UNKNOWN'
      time = m['timestamp'] ? " #{Time.at(m['timestamp']).strftime('%Y-%m-%d %H:%M %Z')}" : ''
      "#{TYPE_ICONS.fetch(type, '⚠️ ')} [#{type}]#{time}\n     #{m['plain']}"
    end
    MCP::Tool::Response.new([{ type: 'text',
                               text: "🩺 Diagnosis Messages (#{messages.size})\n#{'─' * 60}\n#{rows.join("\n\n")}" }])
  rescue PiholeClient::ApiError => e
    MCP::Tool::Response.new([{ type: 'text', text: "Error: #{e.message}" }], error: true)
  end
end
