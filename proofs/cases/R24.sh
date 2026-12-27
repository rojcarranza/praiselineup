#!/bin/sh
# Replays the order that breaks R24 in the spec, and its neighbours, on the app's own timer, song page reading, store and sync, built for
# the Mac with a pretend server (app/Sources/R24Replay). The orders are shared out over eight runs at once, since each mostly waits on its
# phones' files.
set -eu
here=$(cd "$(dirname "$0")" && pwd)/app
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"
work=$(mktemp -d "${TMPDIR:-/tmp}/r24.XXXXXX")
trap 'rm -rf "$work"' EXIT

swift build --package-path "$here" --product R24Replay -j 4 >"$work/build.log" 2>&1 || {
  grep 'swift:[0-9]*:[0-9]*:.*error:' "$work/build.log" | sort -u | cut -c1-300 | tail -5
  echo "the app's files did not build for the Mac"
  exit 1
}
program=$(swift build --package-path "$here" --show-bin-path)/R24Replay

# The app's code reads its settings and folders from the home folder, so each run gets an empty one.
for part in 0 1 2 3 4 5 6 7; do
  mkdir "$work/home$part"
  CFFIXED_USER_HOME="$work/home$part" "$program" "$part" 8 "$work/home$part" >"$work/out$part" 2>&1 || echo "a run stopped early" >>"$work/out$part" &
done
wait
grep -h '^broken:\|Fatal\|stopped early' "$work"/out? || true
# Each run's last line: orders played, those whose page showed the timing, those whose saved order reached the other phone, those that broke.
tail -q -n 1 "$work"/out? | awk '
  NF == 4 && /^[0-9 ]+$/ { runs++; played += $1; timed += $2; shared += $3; broken += $4 }
  END {
    printf "%d orders played: the page showed a timing in %d, a saved order reached the other phone in %d, %d broke the rule\n", played, timed, shared, broken
    exit !(runs == 8 && played > 0 && timed > 0 && shared > 0 && broken == 0)
  }'
