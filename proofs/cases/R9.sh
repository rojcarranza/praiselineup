#!/bin/sh
# Replays R9's broken order on the app's own store, sign-in and sync, with a pretend server (app/Sources/SessionGroupsReplay): a person who saved
# a group's song signs out and keeps their own songs. Each line does it with every request of one kind of work on its way in turn, and no
# file of the phone may hold a word or an id of a group after it, while the person's own song and its settings, and those of a starter song, stay.
# Beside them app/nothing_left.sh fills every place the app keeps something and has the person or a group leave.
set -eu
here=$(cd "$(dirname "$0")/app" && pwd)
said=$(mktemp "${TMPDIR:-/tmp}/r9.XXXXXX")
trap 'rm -f "$said"' EXIT
sh "$here/nothing_left.sh" 'keep|leave|leave-other|ended' >"$said" 2>&1 </dev/null &
orders=$!
sh "$here/replay.sh" SessionGroupsReplay <<'ORDERS'
R9 sync answered keep nobody => kept
R9 sync unanswered keep nobody => kept
R9 refresh answered keep nobody => kept
R9 reopen answered keep nobody => kept
R9 open answered keep nobody => kept
R9 join answered keep nobody => kept
R9 leave answered keep nobody => kept
R9 sync answered erase nobody => kept
ORDERS
wait $orders || {
  tail -1 "$said" >&2
  exit 1
}
