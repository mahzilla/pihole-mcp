# Pi-hole MCP Server

[![Tests](https://github.com/mahzilla/pihole-mcp/actions/workflows/test.yml/badge.svg)](https://github.com/mahzilla/pihole-mcp/actions/workflows/test.yml)

An [MCP](https://modelcontextprotocol.io) server that lets Claude (or any MCP client) look at your [Pi-hole](https://pi-hole.net). Ask questions like "what got blocked in the last hour?" or "why is this site being blocked?" in plain English, and Claude answers using live data from your Pi-hole.

It talks to the Pi-hole v6 REST API and is written in Ruby with the official [`mcp` gem](https://github.com/modelcontextprotocol/ruby-sdk).

The server is **read only** on purpose. It can't change your blocking settings, lists, or config, so it's safe to leave connected.

## What it can do

The server exposes 21 tools.

**Stats**

| Tool | What it does |
|---|---|
| `get_summary` | Today's totals: queries, blocked count and percent, unique domains, active clients, gravity size |
| `get_queries` | The most recent DNS queries, marked as allowed or blocked (up to 100) |
| `get_top_domains` | The most queried and the most blocked domains |
| `get_top_clients` | The devices making the most DNS queries |
| `get_recent_blocked` | The domain that was blocked most recently |
| `get_query_types` | Breakdown of query types (A, AAAA, HTTPS, and so on) |
| `get_upstreams` | Which upstream DNS servers are answering and how often |
| `get_history` | Query and block counts over the last 24 hours |

**Blocking and lists**

| Tool | What it does |
|---|---|
| `get_blocking_status` | Whether blocking is on, and how long any temporary pause has left |
| `list_domains` | Your allow and deny list entries, exact or regex (wildcards are regex in Pi-hole v6) |
| `search_domain` | Finds every list or rule that matches a domain, so you can see why it's blocked or allowed |
| `get_lists` | Your subscribed blocklists and allowlists |

**Network**

| Tool | What it does |
|---|---|
| `get_network_devices` | Devices Pi-hole has seen, with names, IPs, and MAC addresses |
| `get_client_suggestions` | Clients Pi-hole knows about, useful when setting up groups |
| `get_dhcp_leases` | Current DHCP leases, if Pi-hole is your DHCP server |
| `get_gateway` | The network gateway as Pi-hole sees it |
| `get_interfaces` | Network interfaces on the Pi-hole host |

**System**

| Tool | What it does |
|---|---|
| `get_version` | Pi-hole, FTL, and web interface versions, and whether updates are available |
| `get_system_info` | Uptime, CPU load, and memory use on the Pi-hole host |
| `get_sensors` | Hardware sensor readings like CPU temperature |
| `get_diagnosis_messages` | Warnings and errors Pi-hole has flagged |

## Requirements

- Ruby 3.3 or newer, plus Bundler
- Pi-hole v6 (v5 uses a different API and won't work)
- A machine that can reach your Pi-hole over the network

## Install

```bash
git clone https://github.com/mahzilla/pihole-mcp.git
cd pihole-mcp
bundle install
```

## Setup

Copy the example config and fill in your details:

```bash
cp .env.example .env
```

| Variable | Default | What it is |
|---|---|---|
| `PIHOLE_URL` | `http://pi.hole` | Base URL of your Pi-hole, like `http://192.168.0.53` |
| `PIHOLE_PASSWORD` | unset | Your Pi-hole password. Leave it blank if your Pi-hole has none. |
| `PIHOLE_VERIFY_SSL` | `true` | Checks the certificate of an `https://` URL. Set to `false` to skip the check. For Pi-hole's own certificate, see below for a safer option. |

`.env` is gitignored, so your password won't end up in a commit. Variables set in your shell or in your MCP client's config take priority over `.env`.

**Tip:** use an app password instead of your main web password. In the Pi-hole web interface, turn on Expert mode, go to Settings, then Web interface / API, and choose "Configure app password". Since this server only reads data, the app password doesn't need any extra permissions.

To check that everything works, start the server by hand:

```bash
./run.sh
```

You should see `Authenticated to ...` and `Server ready (21 tools)`. Press Ctrl+C to stop it.

### HTTPS with Pi-hole's own certificate

The certificate Pi-hole generates is signed by its own certificate authority, which your computer doesn't trust yet. Instead of turning verification off, copy `/etc/pihole/tls_ca.crt` from your Pi-hole and point `SSL_CERT_FILE` at it, in `.env` or your MCP client's config. Only the Pi-hole user can read that file, so you'll need `sudo` to copy it.

```bash
SSL_CERT_FILE=/path/to/tls_ca.crt
```

The name in `PIHOLE_URL` has to be one on the certificate, such as `pi.hole`.

## Connect it to Claude

Both examples use `run.sh`, which finds Ruby from your PATH (or from mise or rbenv) and picks up your `.env`. Replace `/path/to/pihole-mcp` with the real path.

### Claude Code

```bash
claude mcp add pihole -- /path/to/pihole-mcp/run.sh
```

Add `--scope user` to make it available in every project. If you'd rather not use a `.env` file, pass the settings directly:

```bash
claude mcp add pihole \
  -e PIHOLE_URL=http://pi.hole \
  -e PIHOLE_PASSWORD=your-app-password \
  -- /path/to/pihole-mcp/run.sh
```

### Claude Desktop

Open Settings, then Developer, then Edit Config, and add this to `claude_desktop_config.json`:

```json
{
  "mcpServers": {
    "pihole": {
      "command": "/path/to/pihole-mcp/run.sh"
    }
  }
}
```

If you're not using `.env`, add an `env` block:

```json
{
  "mcpServers": {
    "pihole": {
      "command": "/path/to/pihole-mcp/run.sh",
      "env": {
        "PIHOLE_URL": "http://pi.hole",
        "PIHOLE_PASSWORD": "your-app-password"
      }
    }
  }
}
```

Restart Claude Desktop and the Pi-hole tools will show up.

## Example conversation

> **You:** My smart TV app keeps failing to load. Is Pi-hole blocking something?
>
> **Claude:** *(calls `get_queries` and `search_domain`)* In the last 100 queries, the TV at 192.168.0.40 was blocked 12 times, all for `cdn.example-tv.com`. That domain matches a rule in one of your subscribed blocklists. Everything else from the TV is going through fine.
>
> **You:** Is blocking even turned on right now?
>
> **Claude:** *(calls `get_blocking_status`)* Yes, blocking is enabled with no temporary pause.
>
> **You:** How's the Pi-hole itself doing?
>
> **Claude:** *(calls `get_system_info` and `get_version`)* It's been up for 12 days with low CPU load and about 30% memory use. There's an FTL update available if you want to run `pihole -up`.

Other things to try:

- "Give me today's Pi-hole summary."
- "Which device makes the most DNS queries?"
- "What are the top blocked domains today?"
- "Are there any Pi-hole warnings I should know about?"

## How it works

Pi-hole v6 uses session-based auth. The server logs in once at startup, reuses that session for every tool call, logs in again automatically if the session expires, and logs out when it exits. Logging out matters because Pi-hole limits how many API sessions can be open at once.

The server connects to a single Pi-hole. If you run more than one, add a separate server entry for each with its own `PIHOLE_URL`.

## Development

```bash
bundle exec rake        # lint, then specs
bundle exec rake spec   # RSpec only
bundle exec rake lint   # RuboCop only
bundle exec rake audit  # check gems for known vulnerabilities
```

The specs use RSpec and fake the Pi-hole API with WebMock, so they don't need a real Pi-hole. GitHub Actions runs RuboCop, bundler-audit, and the specs on every push and pull request.

Project layout:

```
server.rb                    Entry point: loads config, registers tools, starts stdio transport
lib/pihole_client.rb         Pi-hole v6 REST API client (auth, retries, errors)
lib/tools/                   One MCP tool class per tool, grouped by area
spec/                        RSpec specs with a mocked Pi-hole API
```

## Security

- The server only reads from Pi-hole. It has no tools that change settings, lists, or blocking.
- Keep your password in `.env` or your MCP client's config, never in code. `.env` is gitignored.
- HTTPS certificates are verified by default. `PIHOLE_VERIFY_SSL=false` turns that off, which lets someone who can intercept your network traffic impersonate your Pi-hole and capture your password.
- Dependabot opens weekly pull requests for gem and GitHub Actions updates, bundler-audit checks every build for gems with known vulnerabilities, and CodeQL scans the code.

If you find a security problem, please report it privately through GitHub's "Report a vulnerability" button on the Security tab rather than opening a public issue.

## License

[MIT](LICENSE)
