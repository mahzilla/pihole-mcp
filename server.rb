#!/usr/bin/env ruby
# frozen_string_literal: true

# ─────────────────────────────────────────────────────────────────────────────
# Pi-hole MCP Server
#
# Exposes read-only Pi-hole v6 tools to MCP clients (Claude Desktop, Claude
# Code, and others) over stdio. See README.md for setup.
#
# Configuration comes from environment variables, optionally loaded from a
# .env file next to this script (copy .env.example to get started):
#   PIHOLE_URL       Pi-hole base URL (default: http://pi.hole)
#   PIHOLE_PASSWORD  Pi-hole web or app password (leave unset if none)
#   PIHOLE_VERIFY_SSL  Set to "false" to skip HTTPS certificate checks
#                      (default: true)
# ─────────────────────────────────────────────────────────────────────────────

require 'dotenv'
Dotenv.load(File.join(__dir__, '.env'))

require 'mcp'
require_relative 'lib/pihole_client'
require_relative 'lib/tools/stats_tools'
require_relative 'lib/tools/blocking_tools'
require_relative 'lib/tools/domain_tools'
require_relative 'lib/tools/network_tools'
require_relative 'lib/tools/info_tools'
require_relative 'lib/tools/search_network_tools'

# ── Configuration ─────────────────────────────────────────────────────────────

PIHOLE_URL        = ENV.fetch('PIHOLE_URL', 'http://pi.hole')
PIHOLE_PASSWORD   = ENV.fetch('PIHOLE_PASSWORD', '').then { |value| value.empty? ? nil : value }
PIHOLE_VERIFY_SSL = ENV.fetch('PIHOLE_VERIFY_SSL', 'true') != 'false'

# ── Shared Pi-hole client, used by every tool ─────────────────────────────────

PIHOLE_CLIENT = PiholeClient.new(base_url: PIHOLE_URL, password: PIHOLE_PASSWORD, verify_ssl: PIHOLE_VERIFY_SSL)

if !PIHOLE_VERIFY_SSL && PIHOLE_URL.downcase.start_with?('https://')
  warn "[pihole-mcp] Warning: Certificate verification is off for #{PIHOLE_URL}"
end

begin
  PIHOLE_CLIENT.login
  warn "[pihole-mcp] Authenticated to #{PIHOLE_URL}"
rescue PiholeClient::ApiError => e
  warn "[pihole-mcp] Warning: Could not log in: #{e.message}"
  warn '[pihole-mcp] Continuing; tools will report errors until Pi-hole accepts requests.'
rescue StandardError => e
  warn "[pihole-mcp] Warning: Could not connect to Pi-hole: #{e.message}"
  warn '[pihole-mcp] Continuing; tools will report errors until Pi-hole is reachable.'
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
  GetDiagnosisMessagesTool
].freeze

# ── Server ────────────────────────────────────────────────────────────────────

server = MCP::Server.new(
  name: 'pihole-mcp',
  version: '1.1.0',
  tools: ALL_TOOLS
)

transport = MCP::Server::Transports::StdioTransport.new(server)

# Release the Pi-hole API session on exit so seats aren't exhausted.
# Runs on stdin EOF, SIGINT, and SIGTERM.
at_exit do
  warn "[pihole-mcp] Logged out of #{PIHOLE_URL}" if PIHOLE_CLIENT.logout
rescue StandardError => e
  warn "[pihole-mcp] Warning: Logout failed: #{e.message}"
end

warn "[pihole-mcp] Server ready (#{ALL_TOOLS.size} tools). Listening on stdio..."
transport.open
