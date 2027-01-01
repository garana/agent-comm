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

# watch-all must stop on TERM (it used to swallow it and loop forever).
kill "$wpid" 2>/dev/null
i=0
while kill -0 "$wpid" 2>/dev/null && [ "$i" -lt 30 ]; do
  sleep 0.1; i=$((i + 1))
done
if kill -0 "$wpid" 2>/dev/null; then
  fail "watch-all did not exit on TERM"; kill -9 "$wpid" 2>/dev/null
else
  pass "watch-all exits on TERM"
fi
wait "$wpid" 2>/dev/null

# Its temp file is cleaned up on exit.
tmpn=$(ls "$AGENT_BUS_DIR"/agentbus.* 2>/dev/null | wc -l | tr -d ' ')
assert_eq 0 "$tmpn" "watch-all removes its temp file on exit"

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
