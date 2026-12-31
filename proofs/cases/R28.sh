#!/bin/sh
# Replays the orders that broke R28 in the spec, and their neighbours, on the app's own store, sign-in and sync, with a pretend server of
# two churches (app/Sources/DatesAndFeedReplay): the lines of app/dates-and-feed.txt that name no post. A person joins and gets a part, a
# role changes, a new date is refused, and a group opened offline has to show what Home read. R29.sh runs the other lines.
# The program holds both rules after every step.
# Then it plays the random orders (app/random-orders.sh), which hold R28 and the facts beside it for what a group shares, its notes and
# drawings left out (app/Sources/RandomOrders/Kinds.swift), once their pretend server is known to answer as the real one (app/compared.txt).
set -eu
here=$(cd "$(dirname "$0")" && pwd)/app
grep -v post "$here/dates-and-feed.txt" | sh "$here/replay.sh" DatesAndFeedReplay
python3 "$here/same_answers.py" --compared
exec sh "$here/random-orders.sh"
