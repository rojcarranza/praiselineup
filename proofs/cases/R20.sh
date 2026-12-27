#!/bin/sh
# Plays R20's orders on the app's own store, built for the Mac: a person's two phones and a pretend server (app/Sources/MarkCases).
set -eu
here=$(cd "$(dirname "$0")" && pwd)/app
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"
work=$(mktemp -d "${TMPDIR:-/tmp}/r20.XXXXXX")
trap 'rm -rf "$work"' EXIT

swift build --package-path "$here" --product MarkCases -j 4 >"$work/build.log" 2>&1 || {
  grep 'swift:[0-9]*:[0-9]*:.*error:' "$work/build.log" | sort -u | cut -c1-300 | tail -5
  echo "the app's files did not build for the Mac"
  exit 1
}
# The app's code reads its settings and folders from the home folder, so the run gets an empty one.
mkdir "$work/home"
CFFIXED_USER_HOME="$work/home" TMPDIR="$work/home/" "$(swift build --package-path "$here" --show-bin-path)/MarkCases"
