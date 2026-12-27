#!/bin/sh
# Plays the orders in one rule's file (setlist.sh R4) on the app's own store and sync, and compares what each leaves with what the rule says.
set -eu
here=$(cd "$(dirname "$0")" && pwd)
work=$(mktemp -d "${TMPDIR:-/tmp}/setlist.XXXXXX")
trap 'rm -rf "$work"' EXIT
sed 's/ => .*//' "$here/$1.txt" >"$work/orders"
sh "$here/app/run.sh" SetlistCases <"$work/orders" >"$work/answers"
# R4 is about what the team reads; R6 also about whether each phone shows it, since phones may agree on a date that lost a leader's change.
case $1 in R4) part=1 ;; *) part=1,2 ;; esac
cut -f"$part" "$work/answers" | sed "s/$(printf '\t')/; /" | paste -d '\t' "$work/orders" - | sed "s/$(printf '\t')/ => /" >"$work/got"
diff "$here/$1.txt" "$work/got" >&2 || {
  echo "$1: the lines marked < say what the rule asks for, the lines marked > what the app did." >&2
  exit 1
}
echo "$1: the app did as the rule says in every one of $(wc -l <"$work/orders" | tr -d ' ') orders."
