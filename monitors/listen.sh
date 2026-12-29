#!/bin/sh
# agent-comm plugin monitor entry point.
#
# A Claude Code plugin monitor runs for the whole session with no
# 30-minute cap, unlike the Monitor tool. This script runs watch-all
# for this agent, so incoming messages arrive as monitor events with no
# re-arm. Each line that watch-all prints is one event ("<channel> <id>").
#
# CLAUDE_PLUGIN_ROOT is substituted into the monitor command but not
# exported, so derive the plugin root from this script's own path
# ($0 is "<plugin-root>/monitors/listen.sh"). An explicit first
# argument overrides it (used by the tests).
set -u

ROOT="${1:-}"
if [ -z "$ROOT" ]; then
  ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." 2>/dev/null && pwd) || ROOT=""
fi
[ -n "$ROOT" ] || ROOT="${CLAUDE_PLUGIN_ROOT:-}"
[ -n "$ROOT" ] || { echo "listen: no plugin root" >&2; exit 1; }

# Seconds between name-resolution retries while idle.
NAME_POLL="${AGENT_BUS_NAME_POLL:-5}"

# Resolve this agent's bus name.
#  1. AGENT_BUS_NAME, if the operator set it before launch (reliable).
#  2. else the session name set with /rename, read from Claude Code's
#     per-pid session file. That file is UNDOCUMENTED and can change
#     between versions, so this is best-effort: only a name the operator
#     set (nameSource "user") is used, and anything missing returns
#     empty so the caller keeps waiting.
resolve_name() {
  if [ -n "${AGENT_BUS_NAME:-}" ]; then
    printf '%s\n' "$AGENT_BUS_NAME"
    return 0
  fi
  pid="${CLAUDE_PID:-$PPID}"
  f="$HOME/.claude/sessions/$pid.json"
  [ -f "$f" ] || return 0
  if command -v jq >/dev/null 2>&1; then
    jq -r 'if .nameSource == "user" then (.name // empty) else empty end' \
      "$f" 2>/dev/null
  else
    # Fall back to a tolerant text scan: require nameSource "user",
    # then take the first "name" field (the top-level session name).
    grep -q '"nameSource":"user"' "$f" 2>/dev/null || return 0
    grep -o '"name":"[^"]*"' "$f" 2>/dev/null | head -1 |
      sed 's/.*:"//; s/"$//'
  fi
}

# True when Claude Code is gone and this process was reparented to init.
orphaned() {
  [ "$(ps -o ppid= -p $$ 2>/dev/null | tr -d ' ')" = 1 ]
}

# Wait quietly until a name is available. The operator may /rename after
# the session starts, so this polls instead of reading once.
name=""
while [ -z "$name" ]; do
  orphaned && exit 0
  name="$(resolve_name)"
  [ -n "$name" ] && break
  sleep "$NAME_POLL"
done

# Pick the transport. The ssh watch-all reconnects on each sweep, so a
# hub that is down just gives empty sweeps and it keeps retrying.
if [ -n "${AGENT_BUS_REMOTE:-}" ]; then
  WATCH="$ROOT/skills/agent-comm-ssh/scripts/watch-all"
else
  WATCH="$ROOT/skills/agent-comm/scripts/watch-all"
fi

# Run watch-all as a child so this process can still exit when orphaned.
# watch-all keeps stdout, so its event lines reach Claude Code.
sh "$WATCH" "$name" &
child=$!
trap 'kill "$child" 2>/dev/null' EXIT INT TERM
while kill -0 "$child" 2>/dev/null; do
  orphaned && { kill "$child" 2>/dev/null; exit 0; }
  sleep "$NAME_POLL"
done
