#!/bin/sh
# Answers R21's cases with the app's own store, sync, stage and chart code, built for the Mac from proofs/cases/R21 and run on two pretend
# phones against a pretend server. The cases run in three parts at once, since each case waits on the files its phones save.
set -eu
here=$(cd "$(dirname "$0")" && pwd)/R21
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"
work=$(mktemp -d "${TMPDIR:-/tmp}/r21.XXXXXX")
trap 'rm -rf "$work"' EXIT
cat >"$work/cases"

swift build --package-path "$here" -j 4 >"$work/build.log" 2>&1 || {
  grep 'error:' "$work/build.log" | sort -u | tail -5 >&2
  exit 1
}
program=$(swift build --package-path "$here" --show-bin-path)/PraiseLineup

# The app's code reads its settings and folders from the home folder, so each part gets an empty one.
part() {
  mkdir "$work/home$1"
  sed -n "$2" "$work/cases" | CFFIXED_USER_HOME="$work/home$1" TMPDIR="$work/home$1/" "$program" >"$work/out$1"
}
third=$((($(wc -l <"$work/cases") + 2) / 3))
part 1 "1,${third}p" &
one=$!
part 2 "$((third + 1)),$((2 * third))p" &
two=$!
part 3 "$((2 * third + 1)),\$p"
wait $one
wait $two
cat "$work/out1" "$work/out2" "$work/out3"
