# frozen_string_literal: true

require "net/http"
require "net/https"
require "json"
require "uri"

# Lightweight Pi-hole v6 REST API client.
# Handles session authentication (SID) automatically.
class PiholeClient
  class ApiError < StandardError
    attr_reader :code, :key, :hint

    def initialize(message, code: nil, key: nil, hint: nil)
      super(message)
      @code = code
      @key  = key
      @hint = hint
    end
  end

  # @param base_url [String] e.g. "http://pi.hole" or "https://pi.hole"
  # @param password [String, nil] Pi-hole web password (nil for no-password installs)
  def initialize(base_url:, password: nil)
    @base_url = base_url.chomp("/")
    @password = password
    @sid      = nil
  end

  # ── Auth ────────────────────────────────────────────────────────────────────

  def login
    body = @password ? { password: @password } : {}
    data = request(:post, "/api/auth", body: body, auth: false)
    @sid = data.dig("session", "sid")
    data
  end

  def logout
    return unless @sid

    request(:delete, "/api/auth")
    @sid = nil
  end

  # ── Stats ────────────────────────────────────────────────────────────────────

  def summary
    request(:get, "/api/stats/summary")
  end

  def queries(limit: 100)
    request(:get, "/api/queries", params: { limit: limit })
  end

  def top_domains(limit: 10)
    request(:get, "/api/stats/top_domains", params: { limit: limit })
  end

  def top_clients(limit: 10)
    request(:get, "/api/stats/top_clients", params: { limit: limit })
  end

  def upstreams
    request(:get, "/api/stats/upstreams")
  end

  def query_types
    request(:get, "/api/stats/query_types")
  end

  # ── DNS Blocking ─────────────────────────────────────────────────────────────

  def blocking_status
    request(:get, "/api/dns/blocking")
  end

  # @param enabled [Boolean]
  # @param duration [Integer, nil] seconds to temporarily change blocking (nil = permanent)
  def set_blocking(enabled:, duration: nil)
    body = { blocking: enabled }
    body[:timer] = duration if duration
    request(:post, "/api/dns/blocking", body: body)
  end

  # ── Domains (allow/deny lists) ────────────────────────────────────────────────

  # type: "allow" | "deny" | "allow_regex" | "deny_regex" | "allow_wildcard" | "deny_wildcard"
  def list_domains(type: nil)
    params = type ? { type: type } : {}
    request(:get, "/api/domains", params: params)
  end

  def add_domain(domain:, type: "deny", comment: "Added via MCP", enabled: true)
    request(:post, "/api/domains/#{type}", body: { domain: domain, comment: comment, enabled: enabled })
  end

  def delete_domain(domain:, type: "deny")
    request(:delete, "/api/domains/#{type}/#{URI.encode_uri_component(domain)}")
  end

  # ── Clients ───────────────────────────────────────────────────────────────────

  def clients
    request(:get, "/api/clients")
  end

  # ── Network ───────────────────────────────────────────────────────────────────

  def network_devices
    request(:get, "/api/network/devices")
  end

  # ── DHCP ─────────────────────────────────────────────────────────────────────

  def dhcp_leases
    request(:get, "/api/dhcp/leases")
  end

  # ── Gravity ───────────────────────────────────────────────────────────────────

  def gravity_update
    request(:post, "/api/action/gravity")
  end

  # ── Lists (block-/allow-list URLs) ────────────────────────────────────────────

  def lists(type: nil)
    params = type ? { type: type } : {}
    request(:get, "/api/lists", params: params)
  end

  def add_list(address:, type: "block", comment: "Added via MCP", enabled: true)
    request(:post, "/api/lists", body: { address: address, type: type, comment: comment, enabled: enabled })
  end

  def delete_list(id:)
    request(:delete, "/api/lists/#{id}")
  end

  private

  def ensure_authenticated!
    return if @sid || @password.nil?

    login
  end

  def request(method, path, body: nil, params: {}, auth: true)
    ensure_authenticated! if auth

    uri = URI("#{@base_url}#{path}")
    uri.query = URI.encode_www_form(params) unless params.empty?

    http = Net::HTTP.new(uri.host, uri.port)
    http.use_ssl = uri.scheme == "https"
    http.verify_mode = OpenSSL::SSL::VERIFY_NONE if http.use_ssl?
    http.open_timeout = 10
    http.read_timeout = 30

    req_class = {
      get:    Net::HTTP::Get,
      post:   Net::HTTP::Post,
      delete: Net::HTTP::Delete,
      patch:  Net::HTTP::Patch,
      put:    Net::HTTP::Put
    }.fetch(method)

    req = req_class.new(uri)
    req["Content-Type"] = "application/json"
    req["Accept"]       = "application/json"
    req["sid"]          = @sid if @sid

    req.body = JSON.generate(body) if body

    response = http.request(req)
    parse_response(response)
  end

  def parse_response(response)
    body = response.body.to_s.strip
    data = body.empty? ? {} : JSON.parse(body)

    unless response.is_a?(Net::HTTPSuccess)
      err     = data["error"] || {}
      message = err["message"] || "HTTP #{response.code}"
      raise ApiError.new(message, code: response.code.to_i, key: err["key"], hint: err["hint"])
    end

    data
  rescue JSON::ParserError
    raise ApiError.new("Invalid JSON response: #{body[0, 200]}", code: response.code.to_i)
  end
end
