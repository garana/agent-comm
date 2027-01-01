#!/bin/sh
set -u
. "$(dirname -- "$0")/lib.sh"
setup_bus

CH="a-b"
id=$(send_msg "$CH" "hello world")

# The id is appended to queue.log.
q=$(count_lines "$AGENT_BUS_DIR/$CH/queue.log")
assert_eq 1 "$q" "send appends one id to queue.log"

# The message body lands in inbox/<id> and tmp/ is drained.
assert_eq 1 "$(ls "$AGENT_BUS_DIR/$CH/inbox" | wc -l | tr -d ' ')" \
  "send writes one inbox file"
assert_eq 0 "$(ls "$AGENT_BUS_DIR/$CH/tmp" | wc -l | tr -d ' ')" \
  "send leaves tmp empty"

# recv returns the body.
body=$("$AGENT_COMM_SCRIPTS/recv" "$CH" "$id")
assert_eq "hello world" "$body" "recv returns the message body"

# Two sends get distinct ids (each send is its own process).
id2=$(send_msg "$CH" "second")
if [ "$id" != "$id2" ]; then pass "two sends get distinct ids"; \
  else fail "two sends collided: $id"; fi
assert_eq 2 "$(count_lines "$AGENT_BUS_DIR/$CH/queue.log")" \
  "queue.log has both ids"

finish
