#!/bin/sh
# Builds one of this package's programs and answers the cases it is given on standard input, one line each: run.sh <program>.
# The cases run in three parts at once, since each waits on the files its phones save.
set -eu
here=$(cd "$(dirname "$0")" && pwd)
work=$(mktemp -d "${TMPDIR:-/tmp}/cases.XXXXXX")
trap 'rm -rf "$work"' EXIT
cat >"$work/cases"

mkdir "$work/bin"
program=$(sh "$here/build.sh" "$1" "$work/bin")

# The app's code reads its settings and folders from the home folder, so each part gets an empty one.
part() {
  mkdir "$work/home$1"
  sed -n "$2" "$work/cases" | PL_ORDER_RECORD="${PL_ORDER_RECORD:+$PL_ORDER_RECORD-$1}" CFFIXED_USER_HOME="$work/home$1" TMPDIR="$work/home$1/" "$program" >"$work/out$1"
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
