#!/bin/bash
# RVM needs to be loaded explicitly in non-interactive shells
source "$HOME/.rvm/scripts/rvm"

# Use the same ruby version as your project (reads .ruby-version if present)
cd /path/to/pihole-mcp
exec bundle exec ruby server.rb