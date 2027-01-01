#!/bin/sh
set -u
. "$(dirname -- "$0")/lib.sh"
setup_bus

# Two real channels, each with 5 messages, 3 acked.
for CH in a-b c-d; do
  i=0
  ids=""
  while [ "$i" -lt 5 ]; do
    id=$(send_msg "$CH" "m $i")
    ids="$ids $id"
    i=$((i + 1))
  done
  n=0
  for id in $ids; do
    [ "$n" -lt 3 ] && "$AGENT_COMM_SCRIPTS/ack" "$CH" "$id"
    n=$((n + 1))
  done
done

# A directory that is not a channel (no queue.log) must be skipped.
mkdir -p "$AGENT_BUS_DIR/notachannel"
echo hi > "$AGENT_BUS_DIR/notachannel/readme"

out=$("$AGENT_COMM_SCRIPTS/compact-all" -v)

for CH in a-b c-d; do
  assert_eq 2 "$(count_lines "$AGENT_BUS_DIR/$CH/queue.log")" \
    "$CH compacted to its unacked ids"
  assert_eq 0 "$(count_lines "$AGENT_BUS_DIR/$CH/seen")" "$CH seen emptied"
  assert_eq 2 "$(ls "$AGENT_BUS_DIR/$CH/inbox" | wc -l | tr -d ' ')" \
    "$CH acked inbox files removed"
done

if printf '%s\n' "$out" | grep -q "compact-all: 2 channel"; then
  pass "compact-all reports two channels (skips the non-channel dir)"
else
  fail "channel count wrong: $out"
fi

finish
