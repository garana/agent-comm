#!/bin/sh
set -u
. "$(dirname -- "$0")/lib.sh"
setup_bus

CH="a-b"

# Batch 1: 40 messages, ack the first 20.
i=0
b1=""
while [ "$i" -lt 40 ]; do
  id=$(send_msg "$CH" "b1 $i")
  b1="$b1 $id"
  i=$((i + 1))
done
n=0
acked=""
for id in $b1; do
  if [ "$n" -lt 20 ]; then
    "$AGENT_COMM_SCRIPTS/ack" "$CH" "$id"
    acked="$acked $id"
  fi
  n=$((n + 1))
done

# Background sender: 30 more messages, spaced a little.
sender() {
  j=0
  while [ "$j" -lt 30 ]; do
    send_msg "$CH" "b2 $j" >/dev/null
    j=$((j + 1))
    sleep 0.02
  done
}
sender &
spid=$!

# Hammer compact while the sender runs.
k=0
while kill -0 "$spid" 2>/dev/null && [ "$k" -lt 40 ]; do
  "$AGENT_COMM_SCRIPTS/compact" "$CH" >/dev/null 2>&1 || true
  k=$((k + 1))
  sleep 0.05
done
wait "$spid" 2>/dev/null
"$AGENT_COMM_SCRIPTS/compact" "$CH" >/dev/null 2>&1 || true

# Expect 50 unacked: 20 leftover from batch 1 plus 30 from batch 2.
pend=$("$AGENT_COMM_SCRIPTS/pending" "$CH")
cnt=$(printf '%s\n' "$pend" | grep -c .)
assert_eq 50 "$cnt" "no unacked id lost or duplicated under concurrency"

dups=$(printf '%s\n' "$pend" | sort | uniq -d | grep -c . || true)
assert_eq 0 "$dups" "no duplicate ids in the queue"

# Acked ids are gone from the queue and their inbox files removed.
leak=0
for id in $acked; do
  printf '%s\n' "$pend" | grep -qx "$id" && leak=1
  [ -f "$AGENT_BUS_DIR/$CH/inbox/$id" ] && leak=1
done
assert_eq 0 "$leak" "acked ids dropped and their inbox files removed"

assert_eq 0 "$(count_lines "$AGENT_BUS_DIR/$CH/seen")" "seen emptied"

finish
