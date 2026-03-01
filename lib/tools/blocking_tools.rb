# frozen_string_literal: true

require "mcp"

# Check Pi-hole blocking status
class GetBlockingStatusTool < MCP::Tool
  tool_name "get_blocking_status"
  description "Check whether Pi-hole DNS blocking is currently enabled or disabled."

  annotations(
    title: "Get Blocking Status",
    read_only_hint: true,
    destructive_hint: false,
    idempotent_hint: true
  )

  def self.call(server_context:)
    client = server_context[:pihole]
    data   = client.blocking_status

    blocking = data["blocking"]
    timer    = data["timer"]

    status = blocking ? "✅ ENABLED" : "🔴 DISABLED"
    text   = "DNS Blocking: #{status}"
    text  += "\nTemporary override expires in: #{timer}s" if timer && timer > 0

    MCP::Tool::Response.new([{ type: "text", text: text }])
  rescue PiholeClient::ApiError => e
    MCP::Tool::Response.new([{ type: "text", text: "Error: #{e.message}" }], is_error: true)
  end
end

# Enable Pi-hole blocking
class EnableBlockingTool < MCP::Tool
  tool_name "enable_blocking"
  description "Enable Pi-hole DNS ad blocking."

  annotations(
    title: "Enable Blocking",
    read_only_hint: false,
    destructive_hint: false,
    idempotent_hint: true
  )

  def self.call(server_context:)
    client = server_context[:pihole]
    client.set_blocking(enabled: true)

    MCP::Tool::Response.new([{ type: "text", text: "✅ Pi-hole blocking has been ENABLED." }])
  rescue PiholeClient::ApiError => e
    MCP::Tool::Response.new([{ type: "text", text: "Error: #{e.message}" }], is_error: true)
  end
end

# Disable Pi-hole blocking (permanently or temporarily)
class DisableBlockingTool < MCP::Tool
  tool_name "disable_blocking"
  description <<~DESC
    Disable Pi-hole DNS ad blocking. Optionally specify a duration in seconds
    after which blocking will automatically re-enable (e.g. 300 = 5 minutes).
    If no duration is given, blocking is disabled until manually re-enabled.
  DESC

  annotations(
    title: "Disable Blocking",
    read_only_hint: false,
    destructive_hint: true,
    idempotent_hint: false
  )

  input_schema(
    properties: {
      duration: {
        type: "integer",
        description: "Seconds to disable blocking (omit for permanent until re-enabled manually)"
      }
    }
  )

  def self.call(duration: nil, server_context:)
    client = server_context[:pihole]
    client.set_blocking(enabled: false, duration: duration&.to_i)

    msg = if duration && duration.to_i > 0
            minutes = duration.to_i / 60
            seconds = duration.to_i % 60
            time_str = [("#{minutes}m" if minutes > 0), ("#{seconds}s" if seconds > 0)].compact.join(" ")
            "🔴 Pi-hole blocking DISABLED for #{time_str}, then auto-re-enabled."
          else
            "🔴 Pi-hole blocking DISABLED indefinitely. Use enable_blocking to re-enable."
          end

    MCP::Tool::Response.new([{ type: "text", text: msg }])
  rescue PiholeClient::ApiError => e
    MCP::Tool::Response.new([{ type: "text", text: "Error: #{e.message}" }], is_error: true)
  end
end
