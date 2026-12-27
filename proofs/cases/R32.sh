#!/bin/sh
# Plays R32's cases on the app's own store, sign-in, feature switches and sync, built for the Mac, with a pretend server (app/Sources/R32Cases).
set -eu
exec sh "$(cd "$(dirname "$0")" && pwd)/app/run.sh" R32Cases
