#!/bin/bash
# Launcher for MCP clients. Apps like Claude Desktop start servers without
# your shell profile, so add common Ruby version manager shims to PATH.
for shims in "$HOME/.local/share/mise/shims" "$HOME/.rbenv/shims"; do
  [ -d "$shims" ] && PATH="$shims:$PATH"
done
export PATH

cd "$(dirname "$0")" || exit 1
exec bundle exec ruby server.rb
