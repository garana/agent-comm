#!/bin/sh
set -u
. "$(dirname -- "$0")/lib.sh"
setup_bus

export AGENT_BUS_POLL=1   # sweep fast so the test is short

# We are "me". Two channels are ours; one is someone else's.
a1=$(send_msg "a-me" "from a")
b1=$(send_msg "b-me" "from b")
x1=$(send_msg "x-other" "not ours")

out="$AGENT_BUS_DIR/wall.out"
# Keep watch-all's temp file inside the throwaway bus so it is cleaned up.
TMPDIR="$AGENT_BUS_DIR" "$AGENT_COMM_SCRIPTS/watch-all" "me" \
  > "$out" 2>/dev/null &
wpid=$!
sleep 2                     # first sweep (backlog)
a2=$(send_msg "a-me" "again")
sleep 3                     # detect the new one
kill -9 "$wpid" 2>/dev/null # watch-all traps TERM; use KILL to stop it
wait "$wpid" 2>/dev/null

if grep -qx "a-me $a1" "$out"; then pass "sweeps our channel a-me"; \
  else fail "missed a-me backlog"; fi
if grep -qx "b-me $b1" "$out"; then pass "sweeps our channel b-me"; \
  else fail "missed b-me backlog"; fi
if grep -qx "a-me $a2" "$out"; then pass "follows a new id on a-me"; \
  else fail "missed the new a-me id"; fi
if grep -q "x-other" "$out"; then fail "emitted a channel that is not ours"; \
  else pass "ignores channels that are not ours"; fi

# An unacked id is listed once per run, not on every sweep.
dups=$(sort "$out" | uniq -d | grep -c . || true)
assert_eq 0 "$dups" "no id emitted twice in one run"

finish
