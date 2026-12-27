#!/bin/sh
# Replays the orders that broke R28 in the spec, and their neighbours, on the app's own store, sign-in and sync, with a pretend server of
# two churches (app/Sources/DatesAndFeedReplay): the lines of app/dates-and-feed.txt that name no post. A person joins and gets a part, a
# role changes, a new date is refused, and a group opened offline has to show what Home read. R29.sh runs the other lines.
# The program holds both rules after every step.
set -eu
here=$(cd "$(dirname "$0")" && pwd)/app
grep -v post "$here/dates-and-feed.txt" | sh "$here/replay.sh" DatesAndFeedReplay
