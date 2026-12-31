#!/bin/sh
# Fills every place the app keeps something, leaves the phone in the ways named, and fails for anything left: nothing_left.sh <way>|<way>...
# The orders are in nothing-left.txt and mean what Sources/NothingLeftReplay/main.swift says. First places.py holds that places.tsv names
# every line of the app that keeps something, so a new one cannot be left out here.
set -eu
here=$(cd "$(dirname "$0")" && pwd)
python3 "$here/places.py"
export PL_PLACES="$here/places.tsv"
grep -E "^($1) " "$here/nothing-left.txt" | sh "$here/replay.sh" NothingLeftReplay
