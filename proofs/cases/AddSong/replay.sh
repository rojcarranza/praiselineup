#!/bin/sh
# Replays the orders of one rule on the app's own import code: sh proofs/cases/AddSong/replay.sh R13
# The last line says what happened, since scripts/proofs.sh shows only that one.
set -eu
rule=$1
cd "$(dirname "$0")"
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"

# AddTarget is declared in a file of the Store, which does not build on its own, so its declaration is taken from there.
target=Sources/PraiseLineup/AddTarget.swift
{ echo "import Foundation"; sed -n '/^enum AddTarget/,/^}/p' ../../../ios/PraiseLineup/Store/Store+Groups.swift; } >"$target"
grep -q "^enum AddTarget" "$target" || { echo "Store+Groups.swift no longer declares AddTarget, which the replay takes from it"; exit 1; }

log=$(mktemp)
trap 'rm -f "$log"' EXIT
swift test --filter "AddSongReplay\\.$rule" >"$log" 2>&1 && code=0 || code=$?
cat "$log"
# A filter that fits no test passes with none run.
if [ "$code" = 0 ] && grep -Eq "Test run with [1-9][0-9]* tests? .*passed" "$log"; then
  echo "the app's import code keeps $rule in every order replayed"
  exit 0
fi
grep -Em1 "recorded an issue|error:" "$log" || echo "no test of $rule ran"
exit 1
