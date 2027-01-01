#!/bin/sh
set -u
. "$(dirname -- "$0")/lib.sh"
setup_bus

CH="a-b"
id1=$(send_msg "$CH" "one")
id2=$(send_msg "$CH" "two")
"$AGENT_COMM_SCRIPTS/ack" "$CH" "$id1"   # acked: replay must skip it

out="$AGENT_BUS_DIR/watch.out"
"$AGENT_COMM_SCRIPTS/watch" "$CH" > "$out" 2>/dev/null &
wpid=$!
sleep 1                                   # replay + enter follow loop
id3=$(send_msg "$CH" "three")             # arrives while watching
sleep 3                                    # poll is 1s; allow detection
kill "$wpid" 2>/dev/null                   # watch has no trap; TERM stops it
wait "$wpid" 2>/dev/null

if grep -qx "$id1" "$out"; then
  fail "watch emitted an acked id"
else
  pass "watch skips the acked id on replay"
fi
if grep -qx "$id2" "$out"; then
  pass "watch replays the unacked backlog"
else
  fail "watch did not replay the unacked id"
fi
if grep -qx "$id3" "$out"; then
  pass "watch follows a new id"
else
  fail "watch did not emit the new id"
fi

finish
