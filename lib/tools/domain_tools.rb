# frozen_string_literal: true

require "mcp"

DOMAIN_TYPES = %w[allow deny allow_regex deny_regex allow_wildcard deny_wildcard].freeze

# List domains on allow/deny lists
class ListDomainsTool < MCP::Tool
  tool_name "list_domains"
  description <<~DESC
    List domains currently on Pi-hole's allow or deny lists.
    Specify a type to filter: allow, deny, allow_regex, deny_regex,
    allow_wildcard, deny_wildcard. Leave blank to list all domains.
  DESC

  annotations(
    title: "List Domains",
    read_only_hint: true,
    destructive_hint: false,
    idempotent_hint: true
  )

  input_schema(
    properties: {
      type: {
        type: "string",
        description: "Filter by list type: allow, deny, allow_regex, deny_regex, allow_wildcard, deny_wildcard",
        enum: DOMAIN_TYPES
      }
    }
  )

  def self.call(type: nil, server_context:)
    client  = server_context[:pihole]
    data    = client.list_domains(type: type)
    domains = data["domains"] || []

    if domains.empty?
      filter_note = type ? " (type: #{type})" : ""
      return MCP::Tool::Response.new([{ type: "text", text: "No domains found#{filter_note}." }])
    end

    header = type ? "Domains — #{type}" : "All Domains"
    rows   = domains.map do |d|
      flag    = d["enabled"] ? "✅" : "⏸️ "
      comment = d["comment"].to_s.empty? ? "" : "  # #{d["comment"]}"
      "#{flag} [#{d["type"]}] #{d["domain"]}#{comment}"
    end

    text = "📋 #{header} (#{domains.size} total)\n#{"─" * 60}\n#{rows.join("\n")}"
    MCP::Tool::Response.new([{ type: "text", text: text }])
  rescue PiholeClient::ApiError => e
    MCP::Tool::Response.new([{ type: "text", text: "Error: #{e.message}" }], is_error: true)
  end
end

# Add a domain to a list
class AddDomainTool < MCP::Tool
  tool_name "add_domain"
  description <<~DESC
    Add a domain to Pi-hole's allow or deny list.
    - deny: blocks this exact domain
    - allow: whitelists this exact domain (overrides block lists)
    - deny_wildcard: blocks domain and all subdomains (e.g. *.example.com)
    - allow_wildcard: whitelists domain and all subdomains
    - deny_regex / allow_regex: regex-based matching
  DESC

  annotations(
    title: "Add Domain",
    read_only_hint: false,
    destructive_hint: false,
    idempotent_hint: false
  )

  input_schema(
    properties: {
      domain: {
        type: "string",
        description: "Domain to add (e.g. ads.example.com)"
      },
      type: {
        type: "string",
        description: "List type: allow, deny (default), allow_regex, deny_regex, allow_wildcard, deny_wildcard",
        enum: DOMAIN_TYPES,
        default: "deny"
      },
      comment: {
        type: "string",
        description: "Optional comment/note for this entry"
      }
    },
    required: ["domain"]
  )

  def self.call(domain:, type: "deny", comment: "Added via MCP", server_context:)
    client = server_context[:pihole]
    client.add_domain(domain: domain, type: type, comment: comment)

    emoji = type.start_with?("allow") ? "✅" : "🚫"
    MCP::Tool::Response.new([{ type: "text", text: "#{emoji} Added '#{domain}' to #{type} list." }])
  rescue PiholeClient::ApiError => e
    msg = e.key == "database_error" ? "#{e.message} (domain may already be in list)" : e.message
    MCP::Tool::Response.new([{ type: "text", text: "Error: #{msg}" }], is_error: true)
  end
end

# Remove a domain from a list
class RemoveDomainTool < MCP::Tool
  tool_name "remove_domain"
  description "Remove a domain from Pi-hole's allow or deny list."

  annotations(
    title: "Remove Domain",
    read_only_hint: false,
    destructive_hint: true,
    idempotent_hint: true
  )

  input_schema(
    properties: {
      domain: {
        type: "string",
        description: "Domain to remove"
      },
      type: {
        type: "string",
        description: "List type the domain is on: allow, deny (default), allow_regex, deny_regex, allow_wildcard, deny_wildcard",
        enum: DOMAIN_TYPES,
        default: "deny"
      }
    },
    required: ["domain"]
  )

  def self.call(domain:, type: "deny", server_context:)
    client = server_context[:pihole]
    client.delete_domain(domain: domain, type: type)

    MCP::Tool::Response.new([{ type: "text", text: "🗑️  Removed '#{domain}' from #{type} list." }])
  rescue PiholeClient::ApiError => e
    MCP::Tool::Response.new([{ type: "text", text: "Error: #{e.message}" }], is_error: true)
  end
end
