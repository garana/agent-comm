#!/bin/sh
set -u
. "$(dirname -- "$0")/lib.sh"
setup_bus

# Stub crontab so the real one is never touched.
BIN="$AGENT_BUS_DIR/bin"
mkdir -p "$BIN"
CRONFILE="$AGENT_BUS_DIR/crontab.txt"
export CRONFILE
cat > "$BIN/crontab" <<'EOF'
#!/bin/sh
f="${CRONFILE:?}"
case "$1" in
  -l) [ -f "$f" ] && cat "$f" || exit 1 ;;
  -r) rm -f "$f" ;;
  -)  cat > "$f" ;;
  *)  echo "stub crontab: bad arg $1" >&2; exit 2 ;;
esac
EOF
chmod 755 "$BIN/crontab"
PATH="$BIN:$PATH"
export PATH

CRON="$AGENT_COMM_SCRIPTS/compact-cron"

assert_eq "not installed" "$("$CRON" status)" "status is clean before install"

"$CRON" install >/dev/null
assert_eq 1 "$(grep -c 'agent-comm-compact' "$CRONFILE")" \
  "install writes one marked line"
if grep -q '0 3 \* \* \*' "$CRONFILE"; then
  pass "default schedule is daily at 03:00"
else
  fail "default schedule missing: $(cat "$CRONFILE")"
fi

# Re-install with a new schedule stays one line (idempotent).
"$CRON" install "*/30 * * * *" >/dev/null
assert_eq 1 "$(grep -c 'agent-comm-compact' "$CRONFILE")" \
  "re-install replaces, does not stack"
if grep -q '\*/30 \* \* \* \*' "$CRONFILE"; then
  pass "re-install updates the schedule"
else
  fail "schedule not updated: $(cat "$CRONFILE")"
fi

# Status reports the installed line.
if "$CRON" status | grep -q "installed:"; then
  pass "status reports the installed line"
else
  fail "status did not report installed"
fi

# Uninstall removes our line.
"$CRON" uninstall >/dev/null
assert_eq "not installed" "$("$CRON" status)" "uninstall removes our line"

finish
