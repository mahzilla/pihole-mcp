# frozen_string_literal: true

require 'net/http'
require 'net/https'
require 'json'
require 'uri'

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

  # What to tell the user when a certificate is rejected.
  module CertificateAdvice
    # A wrong name is fixed in the URL, so don't suggest weakening the check.
    def self.for(error)
      if error.message.match?(/hostname mismatch|does not match the server certificate/)
        return 'Check that PIHOLE_URL uses a name on the certificate.'
      end

      "To trust Pi-hole's own certificate, set SSL_CERT_FILE to a copy of its CA certificate. " \
        'PIHOLE_VERIFY_SSL=false skips the check, which is less safe.'
    end
  end

  def initialize(base_url:, password: nil, verify_ssl: true)
    @base_url   = base_url.chomp('/')
    @password   = password
    @verify_ssl = verify_ssl
    @sid        = nil
  end

  # ── Auth ─────────────────────────────────────────────────────────────────────

  def login
    body = @password ? { password: @password } : {}
    data = request(:post, '/api/auth', body: body, auth: false)
    @sid = data.dig('session', 'sid')
    data
  rescue ApiError => e
    raise unless e.code == 401

    raise ApiError.new("Pi-hole login failed: #{e.message}. Check PIHOLE_PASSWORD.", code: 401, key: e.key)
  end

  # Returns true if a session was open and has been closed.
  def logout
    return false unless @sid

    request(:delete, '/api/auth')
    @sid = nil
    true
  end

  # ── Stats ─────────────────────────────────────────────────────────────────────

  def summary
    request(:get, '/api/stats/summary')
  end

  def queries(limit: 100)
    request(:get, '/api/queries', params: { length: limit })
  end

  def top_domains(limit: 10)
    request(:get, '/api/stats/top_domains', params: { count: limit })
  end

  def top_blocked_domains(limit: 10)
    request(:get, '/api/stats/top_domains', params: { count: limit, blocked: true })
  end

  def top_clients(limit: 10)
    request(:get, '/api/stats/top_clients', params: { count: limit })
  end

  def upstreams
    request(:get, '/api/stats/upstreams')
  end

  def query_types
    request(:get, '/api/stats/query_types')
  end

  def recent_blocked
    request(:get, '/api/stats/recent_blocked')
  end

  def history
    request(:get, '/api/history')
  end

  # ── DNS Blocking ──────────────────────────────────────────────────────────────

  def blocking_status
    request(:get, '/api/dns/blocking')
  end

  # ── Domains ───────────────────────────────────────────────────────────────────

  # Pi-hole v6 filters in the path: /api/domains/{allow|deny}/{exact|regex}.
  # Query parameters are ignored, so they can't be used to filter.
  def list_domains(type: nil, kind: nil)
    path = ['/api/domains', type, (kind if type)].compact.join('/')
    request(:get, path)
  end

  def search_domain(domain)
    request(:get, "/api/search/#{URI.encode_uri_component(domain)}")
  end

  # ── Clients ───────────────────────────────────────────────────────────────────

  def client_suggestions
    request(:get, '/api/clients/_suggestions')
  end

  # ── Network ───────────────────────────────────────────────────────────────────

  def network_devices
    request(:get, '/api/network/devices')
  end

  def gateway
    request(:get, '/api/network/gateway')
  end

  def interfaces
    request(:get, '/api/network/interfaces')
  end

  # ── DHCP ──────────────────────────────────────────────────────────────────────

  def dhcp_leases
    request(:get, '/api/dhcp/leases')
  end

  # ── Info ──────────────────────────────────────────────────────────────────────

  def system_info
    request(:get, '/api/info/system')
  end

  def version
    request(:get, '/api/info/version')
  end

  def sensors
    request(:get, '/api/info/sensors')
  end

  def diagnosis_messages
    request(:get, '/api/info/messages')
  end

  # ── Lists ─────────────────────────────────────────────────────────────────

  def lists(type: nil)
    params = type ? { type: type } : {}
    request(:get, '/api/lists', params: params)
  end

  private

  def ensure_authenticated!
    return if @sid || @password.nil?

    login
  end

  # Sessions expire after inactivity, so on a 401 re-login once and retry.
  def request(method, path, body: nil, params: {}, auth: true)
    perform_request(method, path, body: body, params: params, auth: auth)
  rescue ApiError => e
    raise unless auth && e.code == 401 && @password

    @sid = nil
    perform_request(method, path, body: body, params: params, auth: auth)
  end

  def perform_request(method, path, body: nil, params: {}, auth: true)
    ensure_authenticated! if auth

    uri = URI("#{@base_url}#{path}")
    uri.query = URI.encode_www_form(params) unless params.empty?

    http = Net::HTTP.new(uri.host, uri.port)
    http.use_ssl = uri.scheme == 'https'
    http.verify_mode = @verify_ssl ? OpenSSL::SSL::VERIFY_PEER : OpenSSL::SSL::VERIFY_NONE if http.use_ssl?
    http.open_timeout = 10
    http.read_timeout = 30

    req_class = {
      get: Net::HTTP::Get,
      post: Net::HTTP::Post,
      delete: Net::HTTP::Delete
    }.fetch(method)

    req = req_class.new(uri)
    req['Content-Type'] = 'application/json'
    req['Accept']       = 'application/json'
    req['sid']          = @sid if @sid
    req.body = JSON.generate(body) if body

    response = http.request(req)
    parse_response(response)
  rescue OpenSSL::SSL::SSLError => e
    raise connection_error(e) unless certificate_error?(e)

    raise ApiError, "Could not verify the certificate for Pi-hole at #{@base_url}: #{e.message}. " \
                    "#{CertificateAdvice.for(e)}"
  rescue SocketError, SystemCallError, Timeout::Error => e
    raise connection_error(e)
  end

  def connection_error(error)
    ApiError.new("Could not reach Pi-hole at #{@base_url}: #{error.message}")
  end

  # An untrusted chain and a wrong hostname are reported with different messages.
  def certificate_error?(error)
    error.message.match?(/certificate verify failed|does not match the server certificate/)
  end

  def parse_response(response)
    body = response.body.to_s.strip
    # Pi-hole's search endpoint can repeat a key in one object (seen with
    # "type"). json 3 rejects that by default; keep the last value instead.
    data = body.empty? ? {} : JSON.parse(body, allow_duplicate_key: true)

    unless response.is_a?(Net::HTTPSuccess)
      err     = data['error'] || {}
      message = err['message'] || data.dig('session', 'message') || "HTTP #{response.code}"
      raise ApiError.new(message, code: response.code.to_i, key: err['key'], hint: err['hint'])
    end

    data
  rescue JSON::ParserError
    raise ApiError.new("Invalid JSON response: #{body[0, 200]}", code: response.code.to_i)
  end
end
