#!/bin/bash
# Notch Island status line for Claude Code.
#
# Claude Code runs this script and passes session data as JSON on stdin
# (https://code.claude.com/docs/en/statusline). We save ONLY the `rate_limits`
# object for Notch Island to read, then print a short status line.
# `rate_limits` exists only for Pro, Max and Ultra plans, after the first response.

set -u

input=$(cat)
dir="$HOME/Library/Application Support/NotchIsland"
mkdir -p "$dir"

tmp=$(mktemp "$dir/.status.XXXXXX")
printf '%s' "$input" > "$tmp"

# Extract rate_limits and replace the usage file atomically.
if /usr/bin/plutil -extract rate_limits json -o "$dir/.claude-usage.next" "$tmp" 2>/dev/null; then
  mv -f "$dir/.claude-usage.next" "$dir/claude-usage.json"
fi

model=$(/usr/bin/plutil -extract model.display_name raw -o - "$tmp" 2>/dev/null || true)
five=$(/usr/bin/plutil -extract rate_limits.five_hour.used_percentage raw -o - "$tmp" 2>/dev/null || true)
rm -f "$tmp"

line="${model:-Claude}"
if [ -n "$five" ]; then
  line="$line · 5h ${five%%.*}%"
fi
printf '%s\n' "$line"
