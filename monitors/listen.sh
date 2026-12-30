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

# Build the hub list. Each hub is "local" or a "user@host" ssh target.
#  1. AGENT_BUS_HUBS, a space- or comma-separated list, if set. This is
#     the multi-hub mode: watch the local bus and any number of remote
#     hubs at the same time.
#  2. else AGENT_BUS_REMOTE, one remote hub (the behaviour before this
#     variable existed).
#  3. else the local bus only.
# The name is HUBS, not REMOTES, because the list can contain "local".
if [ -n "${AGENT_BUS_HUBS:-}" ]; then
  hubs=$(printf '%s' "$AGENT_BUS_HUBS" | tr ',' ' ')
elif [ -n "${AGENT_BUS_REMOTE:-}" ]; then
  hubs="$AGENT_BUS_REMOTE"
else
  hubs="local"
fi

LOCAL_WATCH="$ROOT/skills/agent-comm/scripts/watch-all"
SSH_WATCH="$ROOT/skills/agent-comm-ssh/scripts/watch-all"

# Start one watch-all per hub as a child, so this process can still exit
# when orphaned. Each watch-all keeps stdout, so its event lines reach
# Claude Code. The ssh watch-all reconnects on each sweep, so a hub that
# is down just gives empty sweeps and keeps retrying. AGENT_BUS_REMOTE is
# set only for the ssh children, one hub each.
# Track started children as "<pid>:<hub>" tokens (a pid is numeric and a
# hub has no colon, so the split is safe).
watchers=""
for hub in $hubs; do
  [ -n "$hub" ] || continue
  if [ "$hub" = local ]; then
    sh "$LOCAL_WATCH" "$name" &
  else
    AGENT_BUS_REMOTE="$hub" sh "$SSH_WATCH" "$name" &
  fi
  watchers="$watchers $!:$hub"
done

kill_all() {
  for w in $watchers; do kill "${w%%:*}" 2>/dev/null; done
}
trap 'kill_all' EXIT INT TERM

# Supervise the children. Exit when Claude Code is gone, or when every
# watcher has stopped. Report a watcher that exits by its hub name, so a
# hub that went quiet is identifiable (a bare pid is not).
while [ -n "$watchers" ]; do
  orphaned && { kill_all; exit 0; }
  alive=""
  for w in $watchers; do
    if kill -0 "${w%%:*}" 2>/dev/null; then
      alive="$alive $w"
    else
      printf 'listen: watcher for hub %s stopped\n' "${w#*:}"
    fi
  done
  watchers="$alive"
  [ -n "$watchers" ] || break
  sleep "$NAME_POLL"
done
