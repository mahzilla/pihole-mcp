# Pi-hole MCP Server

A [Model Context Protocol (MCP)](https://modelcontextprotocol.io) server for controlling and monitoring **Pi-hole v6** via its REST API, built with the official [`mcp` Ruby gem](https://github.com/modelcontextprotocol/ruby-sdk).

---

## Features

| Category | Tool | Description |
|---|---|---|
| **Stats** | `get_summary` | Queries today, % blocked, gravity size, blocking status |
| | `get_queries` | Recent DNS query log |
| | `get_top_domains` | Top queried and blocked domains |
| | `get_top_clients` | Top network clients by query count |
| **Blocking** | `get_blocking_status` | Check if blocking is on/off |
| | `enable_blocking` | Turn blocking on |
| | `disable_blocking` | Turn blocking off (optionally for N seconds) |
| **Domains** | `list_domains` | List allow/deny list entries |
| | `add_domain` | Add domain to allow or deny list |
| | `remove_domain` | Remove domain from a list |
| **Network** | `get_network_devices` | All devices Pi-hole has seen |
| | `get_dhcp_leases` | Active DHCP leases |
| **Lists** | `get_lists` | Subscription blocklist/allowlist URLs |
| | `add_list` | Add a new subscription list URL |
| | `update_gravity` | Refresh gravity (download all lists) |

---

## Requirements

- Ruby 3.1+
- Pi-hole v6 (the v6 REST API is required; v5 uses a different API)
- `bundler`

---

## Setup

### 1. Install dependencies

```bash
cd pihole-mcp
bundle install
```

### 2. Configure environment variables

| Variable | Default | Description |
|---|---|---|
| `PIHOLE_URL` | `http://pi.hole` | Base URL to your Pi-hole instance |
| `PIHOLE_PASSWORD` | *(unset)* | Your Pi-hole web password. Leave unset if no password is configured. |

### 3. Run the server

```bash
PIHOLE_URL=http://pi.hole PIHOLE_PASSWORD=mysecretpassword ruby server.rb
```

---

## Claude Desktop Integration

Add this to your `claude_desktop_config.json` (usually at `~/Library/Application Support/Claude/claude_desktop_config.json` on macOS):

```json
{
  "mcpServers": {
    "pihole": {
      "command": "ruby",
      "args": ["/absolute/path/to/pihole-mcp/server.rb"],
      "env": {
        "PIHOLE_URL": "http://pi.hole",
        "PIHOLE_PASSWORD": "your_password_here"
      }
    }
  }
}
```

Then restart Claude Desktop. You can now ask Claude things like:

- *"Show me my Pi-hole stats"*
- *"What are the top blocked domains today?"*
- *"Block ads.doubleclick.net"*
- *"Disable Pi-hole for 5 minutes"*
- *"What devices are on my network?"*
- *"Add this blocklist URL: https://..."*

---

## Pi-hole v6 Authentication Notes

Pi-hole v6 uses **session-based authentication** (SID):

1. `POST /api/auth` with your password → receives a session ID (SID)
2. All subsequent requests include the SID as a `sid` header
3. Sessions expire after inactivity; the server logs in at startup

**No password set?** If your Pi-hole has no web password configured, leave `PIHOLE_PASSWORD` unset. Read-only endpoints work without auth; write endpoints still require a password.

**App passwords**: If using a Pi-hole app password (not the main password), make sure `webserver.api.app_sudo` is enabled in your Pi-hole settings for write operations.

---

## Project Structure

```
pihole-mcp/
├── server.rb                  # Entry point — creates & starts MCP server
├── Gemfile
├── README.md
└── lib/
    ├── pihole_client.rb       # Pi-hole v6 REST API client
    └── tools/
        ├── stats_tools.rb     # Summary, queries, top domains/clients
        ├── blocking_tools.rb  # Enable/disable blocking
        ├── domain_tools.rb    # Allow/deny list management
        └── network_tools.rb   # Devices, DHCP, subscription lists
```

---

## Extending

To add a new tool, create a class in one of the `lib/tools/` files:

```ruby
class MyNewTool < MCP::Tool
  tool_name "my_new_tool"
  description "Does something useful."

  input_schema(
    properties: {
      param: { type: "string", description: "A parameter" }
    },
    required: ["param"]
  )

  def self.call(param:, server_context:)
    client = server_context[:pihole]
    # ... call client methods ...
    MCP::Tool::Response.new([{ type: "text", text: "Result: #{param}" }])
  rescue PiholeClient::ApiError => e
    MCP::Tool::Response.new([{ type: "text", text: "Error: #{e.message}" }], is_error: true)
  end
end
```

Then add it to the `ALL_TOOLS` array in `server.rb`.

---

## License

MIT
