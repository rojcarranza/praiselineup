#!/bin/sh
# Replays R16's broken orders on the app's own store, sign-in, sync, stage run, reminders and Live Activity, with a pretend server of two
# churches (app/Sources/OutsideGroupReplay): a person leaves, is removed or signs out while an older plan of practice reminders is still being
# handed to the system, which are the lines with "slow", while stage mode plays the group's set, those with "stage", and on a phone with no free
# space, those with "full". The lines around them hold each request of a sync, a refresh and a reopening in turn. The program holds the rule after
# every step.
here=$(cd "$(dirname "$0")" && pwd)/app
exec sh "$here/replay.sh" OutsideGroupReplay <"$here/outside-group.txt"
