# Shared lock helpers for the agent-comm-ssh protocol. Not a command and
# not sourced locally: send and compact read this file and inject it at
# the top of the command they run on the hub over ssh (nothing needs to
# be installed on the hub).
#
# Per-channel lock, held only around the queue.log append in send and
# around the snapshot in compact, so compaction never rewrites the log
# while a send is appending to it. ack does not take the lock: a lost
# late ack only re-delivers a message, it never loses one.
#
# mkdir is atomic, so it is the lock. The holder writes its epoch to
# <lock>/ts and refreshes it during long work; a waiter steals a lock
# whose ts is older than 30s (a crashed holder) or missing for 5s (a
# holder that died between mkdir and the first ts write).

bus_lock() { # <channel-dir>
  _l="$1/.lock"
  _e=0
  while :; do
    if mkdir "$_l" 2>/dev/null; then date +%s > "$_l/ts"; return 0; fi
    _t=$(cat "$_l/ts" 2>/dev/null || echo "")
    if [ -z "$_t" ]; then
      _e=$((_e + 1))
      [ "$_e" -gt 50 ] && rm -rf "$_l"
    else
      _e=0
      [ "$(($(date +%s) - _t))" -gt 30 ] && rm -rf "$_l"
    fi
    sleep 0.1
  done
}

bus_unlock() { # <channel-dir>
  rm -rf "$1/.lock"
}

bus_touch_lock() { # <channel-dir>  (refresh ts during long work)
  date +%s > "$1/.lock/ts" 2>/dev/null || :
}
