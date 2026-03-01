#!/usr/bin/env ruby
# frozen_string_literal: true

# ─────────────────────────────────────────────────────────────────────────────
# Pi-hole MCP Server
#
# Usage:
#   PIHOLE_URL=http://pi.hole PIHOLE_PASSWORD=yourpassword ruby server.rb
#
# Environment variables:
#   PIHOLE_URL       Pi-hole base URL (default: http://pi.hole)
#   PIHOLE_PASSWORD  Pi-hole web interface password (leave unset if no password)
#
# Claude Desktop / MCP client config example (claude_desktop_config.json):
#   {
#     "mcpServers": {
#       "pihole": {
#         "command": "ruby",
#         "args": ["/path/to/pihole-mcp/server.rb"],
#         "env": {
#           "PIHOLE_URL": "http://pi.hole",
#           "PIHOLE_PASSWORD": "your_password_here"
#         }
#       }
#     }
#   }
# ─────────────────────────────────────────────────────────────────────────────

$LOAD_PATH.unshift(File.expand_path("lib", File.dirname(__FILE__)))

require "mcp"
require_relative "lib/pihole_client"
require_relative "lib/tools/stats_tools"
require_relative "lib/tools/blocking_tools"
require_relative "lib/tools/domain_tools"
require_relative "lib/tools/network_tools"

# ── Configuration ─────────────────────────────────────────────────────────────

PIHOLE_URL      = ENV.fetch("PIHOLE_URL", "http://pi.hole")
PIHOLE_PASSWORD = ENV["PIHOLE_PASSWORD"]  # nil = no password

# ── Build shared Pi-hole client ───────────────────────────────────────────────

pihole_client = PiholeClient.new(base_url: PIHOLE_URL, password: PIHOLE_PASSWORD)

# Authenticate at startup (raises on failure)
begin
  pihole_client.login
  $stderr.puts "[pihole-mcp] Authenticated to #{PIHOLE_URL}"
rescue PiholeClient::ApiError => e
  $stderr.puts "[pihole-mcp] Warning: Authentication failed — #{e.message}"
  $stderr.puts "[pihole-mcp] Continuing; unauthenticated read-only endpoints may still work."
rescue => e
  $stderr.puts "[pihole-mcp] Warning: Could not connect to Pi-hole — #{e.message}"
  $stderr.puts "[pihole-mcp] Continuing; tools will report errors until Pi-hole is reachable."
end

# ── Register all tools ────────────────────────────────────────────────────────

ALL_TOOLS = [
  # Stats
  GetSummaryTool,
  GetQueriesTool,
  GetTopDomainsTool,
  GetTopClientsTool,

  # Blocking status (read-only)
  GetBlockingStatusTool,

  # Domain lists (read-only)
  ListDomainsTool,

  # Network / DHCP / Subscription lists (read-only)
  GetNetworkDevicesTool,
  GetDhcpLeasesTool,
  GetListsTool,
].freeze

# ── Create & start MCP server ─────────────────────────────────────────────────

server = MCP::Server.new(
  name:    "pihole-mcp",
  version: "1.0.0",
  tools:   ALL_TOOLS,
  context: { pihole: pihole_client }
)

transport = MCP::Server::Transports::StdioTransport.new(server)

$stderr.puts "[pihole-mcp] Server ready. Listening on stdio..."
transport.open
