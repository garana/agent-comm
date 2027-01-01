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

# A folder whose name starts with a dash. send refuses to make one, so
# build it by hand. compact-all must skip it (a channel name must start
# with a lowercase letter), not read it as an option and not compact it.
HELP="$AGENT_BUS_DIR/--help"
mkdir -p "$HELP/inbox" "$HELP/tmp"
k=1
while [ "$k" -le 5 ]; do
  id="90$k-x.md"
  echo "body $id" > "$HELP/inbox/$id"
  printf '%s\n' "$id" >> "$HELP/queue.log"
  k=$((k + 1))
done

# A directory that is not a channel (no queue.log) must be skipped too.
mkdir -p "$AGENT_BUS_DIR/notachannel"
echo hi > "$AGENT_BUS_DIR/notachannel/readme"

# compact-all must exit 0 with the odd folders present.
if out=$("$AGENT_COMM_SCRIPTS/compact-all" -v); then
  pass "compact-all exits 0 with invalid folders present"
else
  fail "compact-all failed: $out"
fi

for CH in a-b c-d; do
  assert_eq 2 "$(count_lines "$AGENT_BUS_DIR/$CH/queue.log")" \
    "$CH compacted to its unacked ids"
  assert_eq 0 "$(count_lines "$AGENT_BUS_DIR/$CH/seen")" "$CH seen emptied"
  assert_eq 2 "$(ls "$AGENT_BUS_DIR/$CH/inbox" | wc -l | tr -d ' ')" \
    "$CH acked inbox files removed"
done

# The dash-named folder is left untouched (skipped, not compacted).
assert_eq 5 "$(count_lines "$HELP/queue.log")" "dash-named folder not compacted"

# Verbose reports the skipped folders, and the count is only the two real
# channels.
if printf '%s\n' "$out" | grep -q "skipped: --help (invalid name)"; then
  pass "reports the dash-named folder as skipped"
else
  fail "did not report --help as skipped: $out"
fi
if printf '%s\n' "$out" | grep -q "skipped: notachannel (no queue.log)"; then
  pass "reports the non-channel folder as skipped"
else
  fail "did not report notachannel as skipped: $out"
fi
if printf '%s\n' "$out" | grep -q "compact-all: 2 channel"; then
  pass "counts only the two real channels"
else
  fail "channel count wrong: $out"
fi

finish
