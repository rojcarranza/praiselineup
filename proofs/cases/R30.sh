#!/bin/sh
# Replays the orders that break R30, and their neighbours, on the app's own store, sign-in, sync and share hand-over, built for the Mac from
# proofs/cases/app with a pretend server. The orders are shared out over eight runs at once, since each mostly waits on its phone's files.
set -eu
here=$(cd "$(dirname "$0")" && pwd)/app
work=$(mktemp -d "${TMPDIR:-/tmp}/r30.XXXXXX")
trap 'rm -rf "$work"' EXIT

mkdir "$work/bin"
program=$(sh "$here/build.sh" R30Replay "$work/bin")

# The app's code reads its settings and folders from the home folder, so each run gets an empty one.
for part in 0 1 2 3 4 5 6 7; do
  mkdir "$work/home$part"
  CFFIXED_USER_HOME="$work/home$part" "$program" "$part" 8 "$work/home$part" >"$work/out$part" 2>&1 || echo "a run stopped early" >>"$work/out$part" &
done
wait
grep -h '^broken:' "$work"/out? | head -8 || true
grep -h 'Fatal\|stopped early' "$work"/out? || true
# Each run's last line: orders played, those that ended with both groups left, those that broke.
tail -q -n 1 "$work"/out? | awk '
  NF == 3 && /^[0-9 ]+$/ { runs++; played += $1; left += $2; broken += $3 }
  END {
    printf "%d orders played: both groups were left at the end of %d, %d broke the rule\n", played, left, broken
    exit !(runs == 8 && played > 0 && left == played && broken == 0)
  }'
