#!/bin/sh
# Plays R1's orders on the app's own store and sync, for the Mac (app/Sources/R1Orders), and fails on any order where the server made the song,
# the date or the event more than once. R1.sh [longest] plays longer orders than a push does (R1_orders.py).
set -eu
here=$(cd "$(dirname "$0")" && pwd)
work=$(mktemp -d "${TMPDIR:-/tmp}/r1.XXXXXX")
trap 'rm -rf "$work"' EXIT

python3 "$here/R1_orders.py" "$@" >"$work/orders"
sh "$here/app/run.sh" R1Orders <"$work/orders" >"$work/played"
sed 's/ made .*//' "$work/played" | cmp -s - "$work/orders" || {
  echo "R1: some orders were not played" >&2
  exit 1
}
awk '$4 > 1 { print "R1 fails: " $0; bad++ } END { exit bad > 0 }' "$work/played" >&2 || exit 1

# The same count against a server that knows no key: a replay that cannot see a second song would pass whatever the app did.
printf 'song la\ndate la\nevent la\n' | R1_NO_KEY=1 sh "$here/app/run.sh" R1Orders >"$work/nokey"
[ "$(grep -c ' made 2 sends 2$' "$work/nokey")" = 3 ] || {
  echo "R1: a server that knows no key did not make each thing twice, so this replay counts nothing" >&2
  exit 1
}
