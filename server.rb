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
# Claude Desktop config example (claude_desktop_config.json):
#   {
#     "mcpServers": {
#       "pihole": {
#         "command": "/bin/bash",
#         "args": ["/path/to/pihole-mcp/run.sh"],
#         "env": {
#           "PIHOLE_URL": "http://pi.hole",
#           "PIHOLE_PASSWORD": "your_app_password"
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
require_relative "lib/tools/info_tools"
require_relative "lib/tools/search_network_tools"

# ── Configuration ─────────────────────────────────────────────────────────────

PIHOLE_URL      = ENV.fetch("PIHOLE_URL", "http://pi.hole")
PIHOLE_PASSWORD = ENV["PIHOLE_PASSWORD"]

# ── Shared Pi-hole client (global constant, accessible by all tools) ──────────

PIHOLE_CLIENT = PiholeClient.new(base_url: PIHOLE_URL, password: PIHOLE_PASSWORD)

begin
  PIHOLE_CLIENT.login
  $stderr.puts "[pihole-mcp] Authenticated to #{PIHOLE_URL}"
rescue PiholeClient::ApiError => e
  $stderr.puts "[pihole-mcp] Warning: Authentication failed — #{e.message}"
  $stderr.puts "[pihole-mcp] Continuing; unauthenticated read-only endpoints may still work."
rescue => e
  $stderr.puts "[pihole-mcp] Warning: Could not connect to Pi-hole — #{e.message}"
  $stderr.puts "[pihole-mcp] Continuing; tools will report errors until Pi-hole is reachable."
end

# ── Tools ─────────────────────────────────────────────────────────────────────

ALL_TOOLS = [
  # Stats
  GetSummaryTool,
  GetQueriesTool,
  GetTopDomainsTool,
  GetTopClientsTool,
  GetRecentBlockedTool,
  GetQueryTypesTool,
  GetUpstreamsTool,
  GetHistoryTool,

  # Blocking
  GetBlockingStatusTool,

  # Domains
  ListDomainsTool,
  SearchDomainTool,

  # Network
  GetNetworkDevicesTool,
  GetGatewayTool,
  GetInterfacesTool,
  GetClientSuggestionsTool,

  # DHCP / Lists
  GetDhcpLeasesTool,
  GetListsTool,

  # System info
  GetVersionTool,
  GetSystemInfoTool,
  GetSensorsTool,
  GetDiagnosisMessagesTool,
].freeze

# ── Server ────────────────────────────────────────────────────────────────────

server = MCP::Server.new(
  name:    "pihole-mcp",
  version: "1.1.0",
  tools:   ALL_TOOLS
)

transport = MCP::Server::Transports::StdioTransport.new(server)

# Release the Pi-hole API session on exit so seats aren't exhausted.
# Runs on stdin EOF, SIGINT, and SIGTERM.
at_exit do
  PIHOLE_CLIENT.logout
  $stderr.puts "[pihole-mcp] Logged out of #{PIHOLE_URL}"
rescue => e
  $stderr.puts "[pihole-mcp] Warning: Logout failed — #{e.message}"
end

$stderr.puts "[pihole-mcp] Server ready (#{ALL_TOOLS.size} tools). Listening on stdio..."
transport.open
