#!/bin/sh
# Shared helpers for the agent-comm test suite. Source this at the top of
# each test: . "$(dirname -- "$0")/lib.sh"

# Absolute path of the skill's scripts, resolved from this test's folder.
# The runner exports AGENT_COMM_SCRIPTS; a test run on its own resolves it.
if [ -z "${AGENT_COMM_SCRIPTS:-}" ]; then
  AGENT_COMM_SCRIPTS="$(cd "$(dirname -- "$0")/../skills/agent-comm/scripts" \
    && pwd)"
fi
export AGENT_COMM_SCRIPTS

_pass=0
_fail=0

# Fresh throwaway bus; jitter off so watch tests are fast and stable.
setup_bus() {
  AGENT_BUS_DIR="$(mktemp -d "${TMPDIR:-/tmp}/agentbus-test.XXXXXX")"
  export AGENT_BUS_DIR
  export AGENT_BUS_JITTER=0
  trap 'rm -rf "$AGENT_BUS_DIR"' EXIT INT TERM
}

pass() { _pass=$((_pass + 1)); echo "  ok: $1"; }
fail() { _fail=$((_fail + 1)); echo "  FAIL: $1"; }

assert_eq() { # <expected> <actual> <message>
  if [ "$1" = "$2" ]; then
    pass "$3"
  else
    fail "$3 (want [$1] got [$2])"
  fi
}

assert_true() { # <message> ; reads a command's exit via the caller's "if"
  if [ "$1" = 0 ]; then shift; pass "$1"; else shift; fail "$1"; fi
}

# Send <channel> <body>; prints the new id.
send_msg() {
  printf '%s\n' "$2" | "$AGENT_COMM_SCRIPTS/send" "$1" | sed 's/^sent: //'
}

# Count lines in a file, 0 if it is missing.
count_lines() { # <file>
  if [ -f "$1" ]; then wc -l < "$1" | tr -d ' '; else echo 0; fi
}

# Call last in each test: sets the exit code the runner checks.
finish() {
  echo "  $_pass passed, $_fail failed"
  [ "$_fail" = 0 ]
}
