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

  def self.call
    data   = PIHOLE_CLIENT.blocking_status

    blocking = data["blocking"]
    timer    = data["timer"]

    status = blocking ? "✅ ENABLED" : "🔴 DISABLED"
    text   = "DNS Blocking: #{status}"
    text  += "\nTemporary override expires in: #{timer}s" if timer && timer > 0

    MCP::Tool::Response.new([{ type: "text", text: text }])
  rescue PiholeClient::ApiError => e
    MCP::Tool::Response.new([{ type: "text", text: "Error: #{e.message}" }], error: true)
  end
end
