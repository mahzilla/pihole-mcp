#!/bin/bash
# Launcher for MCP clients that start servers from a non-interactive shell.
# Loads RVM if it is installed, then runs the server from this directory.
[ -s "$HOME/.rvm/scripts/rvm" ] && source "$HOME/.rvm/scripts/rvm"

cd "$(dirname "$0")" || exit 1
exec bundle exec ruby server.rb
