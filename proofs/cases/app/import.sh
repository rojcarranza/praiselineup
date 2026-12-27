#!/bin/sh
# Plays the orders of one rule on the app's own import code: import.sh R13. They are tests of this package (Tests/AddSongReplay).
# The last line says what happened, since scripts/proofs.sh shows only that one.
set -eu
rule=$1
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"
log=$(mktemp)
trap 'rm -f "$log"' EXIT
swift test --package-path "$(dirname "$0")" -j 4 --filter "AddSongReplay\\.$rule" >"$log" 2>&1 && code=0 || code=$?
cat "$log"
# A filter that fits no test passes with none run.
if [ "$code" = 0 ] && grep -Eq "Test run with [1-9][0-9]* tests? .*passed" "$log"; then
  echo "the app's import code keeps $rule in every order replayed"
  exit 0
fi
grep -Em1 "recorded an issue|error:" "$log" || echo "no test of $rule ran"
exit 1
