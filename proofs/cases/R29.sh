#!/bin/sh
# Replays the order that broke R29 in the spec, and its neighbours, on the app's own store, sign-in and sync, with a pretend server of two
# churches (app/Sources/DatesAndFeedReplay): the lines of app/dates-and-feed.txt that name a post. A leader removes a post offline and loses
# the role before the removal is sent. R28.sh runs the other lines.
# The program holds both rules after every step.
set -eu
here=$(cd "$(dirname "$0")" && pwd)/app
grep post "$here/dates-and-feed.txt" | sh "$here/replay.sh" DatesAndFeedReplay
