#!/bin/sh
set -u
. "$(dirname -- "$0")/lib.sh"
setup_bus

CH="a-b"
i=0
ids=""
while [ "$i" -lt 5 ]; do
  id=$(send_msg "$CH" "msg $i")
  ids="$ids $id"
  i=$((i + 1))
done

# Ack the first three.
n=0
kept=""
for id in $ids; do
  if [ "$n" -lt 3 ]; then
    "$AGENT_COMM_SCRIPTS/ack" "$CH" "$id"
  else
    kept="$kept $id"
  fi
  n=$((n + 1))
done

out=$("$AGENT_COMM_SCRIPTS/compact" -v "$CH")

assert_eq 2 "$(count_lines "$AGENT_BUS_DIR/$CH/queue.log")" \
  "queue.log keeps only the unacked ids"
assert_eq 0 "$(count_lines "$AGENT_BUS_DIR/$CH/seen")" \
  "seen is emptied"
assert_eq 2 "$(ls "$AGENT_BUS_DIR/$CH/inbox" | wc -l | tr -d ' ')" \
  "acked inbox files are removed"

# The two kept ids are exactly the unacked ones.
okkept=0
for id in $kept; do
  grep -qx "$id" "$AGENT_BUS_DIR/$CH/queue.log" || okkept=1
done
assert_eq 0 "$okkept" "the kept ids are the unacked ones"

# Verbose line reports the right counts.
if printf '%s\n' "$out" | grep -q "kept 2 queued, removed 3 acked"; then
  pass "verbose prints the kept and removed counts"
else
  fail "verbose count line wrong: $out"
fi

# A second compact on a clean channel is a no-op (still two unacked).
"$AGENT_COMM_SCRIPTS/compact" "$CH" >/dev/null
assert_eq 2 "$(count_lines "$AGENT_BUS_DIR/$CH/queue.log")" \
  "re-compact keeps the unacked ids"

finish
