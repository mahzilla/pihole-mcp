# frozen_string_literal: true

require 'mcp'

# Check Pi-hole blocking status
class GetBlockingStatusTool < MCP::Tool
  # Pi-hole v6 reports the status as a string, not a boolean.
  STATUS_LABELS = {
    'enabled' => '✅ ENABLED',
    'disabled' => '🔴 DISABLED',
    'failed' => '⚠️  FAILED'
  }.freeze

  tool_name 'get_blocking_status'
  description 'Check whether Pi-hole DNS blocking is currently enabled or disabled.'

  annotations(
    title: 'Get Blocking Status',
    read_only_hint: true,
    destructive_hint: false,
    idempotent_hint: true
  )

  def self.call
    data = PIHOLE_CLIENT.blocking_status

    timer  = data['timer']
    status = STATUS_LABELS.fetch(data['blocking'], '❓ UNKNOWN')
    text   = "DNS Blocking: #{status}"
    text  += "\nTemporary override expires in: #{timer.ceil}s" if timer&.positive?

    MCP::Tool::Response.new([{ type: 'text', text: text }])
  rescue PiholeClient::ApiError => e
    MCP::Tool::Response.new([{ type: 'text', text: "Error: #{e.message}" }], error: true)
  end
end
