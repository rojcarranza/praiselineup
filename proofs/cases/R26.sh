#!/bin/sh
# Replays R26's broken order and its neighbours on the app's own store, sync, push and stage run (app/Sources/StageReplay): pushes and reminders of
# every kind during a set, and a question about a song a teammate changed that comes up during a set or stands on the screen as one starts. Each
# order that leaves a question open also ends with that question on the screen, so the rule is not kept by dropping it.
set -eu
here=$(cd "$(dirname "$0")" && pwd)
exec sh "$here/app/replay.sh" StageReplay <"$here/app/stage-quiet.txt"
