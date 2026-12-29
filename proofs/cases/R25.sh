#!/bin/sh
# Replays the order that broke R25 in the spec, and its neighbours, on the app's own store, sign-in, sync and stage run, with a pretend server
# of two groups (app/Sources/StageReplay): a set is started and played with and without a connection. The program holds the rule after every step.
set -eu
here=$(cd "$(dirname "$0")" && pwd)/app
exec sh "$here/replay.sh" StageReplay <"$here/stage-offline.txt"
