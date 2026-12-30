#!/bin/sh
# Answers R31's cases with the app's own import, editor, chart, save and combine code (app/Sources/R31Cases).
# Before them it opens, saves and reads back every form of song without a change (app/Sources/SongFileCases): the cases know a song's credits,
# and this holds the same code to its other header lines, notes, chords and key names too. Its answers are no case of R31, so none is printed.
set -eu
sh "$(dirname "$0")/app/replay.sh" SongFileCases >/dev/null <<'ORDERS'
songs 1 of 3 => nothing lost
songs 2 of 3 => nothing lost
songs 3 of 3 => nothing lost
ORDERS
exec sh "$(dirname "$0")/app/run.sh" R31Cases
