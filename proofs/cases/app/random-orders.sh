#!/bin/sh
# Plays random orders of what people change in a group (songs, setlists, dates, events, posts, the parts list, people without the app, away
# days, reports, blocks and live sets) and of a person's own notes, drawings, marks and settings, on three phones of the app's own store and
# sync, against a pretend server of two groups (Sources/RandomOrders says which facts must hold), then the orders of random-orders.txt.
#
#   random-orders.sh                      500 orders of a fixed seed, on each push (../R28.sh)
#   random-orders.sh <seed|new> <count>   the long run of the full run: "new" takes the time as its seed. It goes on after a failure,
#                                         up to PL_ORDER_FAILURES in each part.
#
# PL_ORDER_PARTS parts (6) play at once. An order mostly waits for its phones' requests, so more parts than free processors still pay.
#
# PL_ORDER_RECORDS names a folder that gets, for each part and for the listed orders, a file of what the pretend server heard and answered
# (same-answers.sh).
#
# A failure is one line, "problem: <what broke>: <the shortest order that breaks it> (order <n> of seed <seed>)", and the last line is always
# such a line, since scripts/proofs.sh shows that one alone. A kind of change the app queues that no order played is a failure too.
set -eu
here=$(cd "$(dirname "$0")" && pwd)
seed=${1:-1510} count=${2:-500}
[ "$seed" != new ] || seed=$(date +%s)
work=$(mktemp -d "${TMPDIR:-/tmp}/orders.XXXXXX")
trap 'rm -rf "$work"' EXIT
mkdir "$work/bin"
program=$(sh "$here/build.sh" RandomOrders "$work/bin")
echo "playing $count random orders of seed $seed"

# Each part has a home folder of its own, as run.sh gives its cases.
parts=${PL_ORDER_PARTS:-6}
size=$(((count + parts - 1) / parts))
part() {
  mkdir "$work/home$1"
  first=$((size * $1))
  mine=$((count - first < size ? count - first : size))
  [ "$mine" -gt 0 ] || return 0
  PL_ORDER_RECORD="${PL_ORDER_RECORDS:+$PL_ORDER_RECORDS/$1}" CFFIXED_USER_HOME="$work/home$1" TMPDIR="$work/home$1/" "$program" random "$seed" "$first" "$mine" >"$work/out$1" 2>"$work/err$1" ||
    echo "$?" >"$work/status$1"
}
n=0
while [ "$n" -lt "$parts" ]; do
  part "$n" &
  n=$((n + 1))
done
wait
cat "$work"/out* >"$work/all"

for status in "$work"/status*; do
  [ -f "$status" ] || continue
  n=${status##*status}
  # A part that ends with no failing order of its own has crashed.
  if ! grep -q '^problem: ' "$work/out$n"; then
    echo "problem: part $n of seed $seed ended with $(cat "$status"): $(tail -1 "$work/err$n")" >>"$work/all"
  fi
done
"$program" kinds | while read -r kind; do
  grep -qx "queued $kind" "$work/all" || echo "problem: none of these orders queued a $kind change (Sources/RandomOrders/Kinds.swift)"
done >"$work/missing"
grep '^met ' "$work/all" || true
if grep '^problem: ' "$work/all"; then exit 1; fi
if [ -s "$work/missing" ]; then
  cat "$work/missing"
  exit 1
fi
echo "$count random orders of seed $seed kept every fact"
if ! grep -v '^#' "$here/random-orders.txt" | PL_ORDER_RECORD="${PL_ORDER_RECORDS:+$PL_ORDER_RECORDS/listed}" sh "$here/replay.sh" RandomOrders 2>"$work/hand"; then
  cat "$work/hand" >&2
  echo "problem: $(tail -1 "$work/hand")"
  exit 1
fi
