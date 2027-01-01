#!/bin/sh
set -u
. "$(dirname -- "$0")/lib.sh"
setup_bus

CH="a-b"
id1=$(send_msg "$CH" "one")
id2=$(send_msg "$CH" "two")
id3=$(send_msg "$CH" "three")

# Before any ack, pending lists all three.
n=$("$AGENT_COMM_SCRIPTS/pending" "$CH" | grep -c .)
assert_eq 3 "$n" "pending lists all unacked ids"

# Ack the middle one.
"$AGENT_COMM_SCRIPTS/ack" "$CH" "$id2"

out=$("$AGENT_COMM_SCRIPTS/pending" "$CH")
assert_eq 2 "$(printf '%s\n' "$out" | grep -c .)" "pending drops the acked id"
if printf '%s\n' "$out" | grep -qx "$id2"; then
  fail "acked id still in pending"
else
  pass "acked id not in pending"
fi
if printf '%s\n' "$out" | grep -qx "$id1" && \
   printf '%s\n' "$out" | grep -qx "$id3"; then
  pass "unacked ids still in pending"
else
  fail "an unacked id is missing from pending"
fi

# Ack the rest; pending is then empty and exits cleanly.
"$AGENT_COMM_SCRIPTS/ack" "$CH" "$id1"
"$AGENT_COMM_SCRIPTS/ack" "$CH" "$id3"
if empty=$("$AGENT_COMM_SCRIPTS/pending" "$CH"); then
  cnt=$(printf '%s' "$empty" | grep -c .)
  assert_eq 0 "$cnt" "pending empty after all acked"
else
  fail "pending exited non-zero when all ids acked"
fi

finish
