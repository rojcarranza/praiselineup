#!/bin/sh
# Answers R23's cases with the app's own store, settings, lookups and erase code: one pretend phone a case (app/Sources/R23Cases). Beside them
# app/nothing_left.sh fills every place the app keeps something and erases the phone; anything left there fails this script, whatever the
# cases say.
set -eu
here=$(cd "$(dirname "$0")/app" && pwd)
said=$(mktemp "${TMPDIR:-/tmp}/r23.XXXXXX")
trap 'rm -f "$said"' EXIT
sh "$here/nothing_left.sh" 'erase|justme' >"$said" 2>&1 </dev/null &
orders=$!
sh "$here/run.sh" R23Cases
wait $orders || {
  tail -1 "$said" >&2
  exit 1
}
