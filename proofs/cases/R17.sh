#!/bin/sh
# Runs the app's own store on the cases: one case a line in, one answer a line out.
exec sh "$(dirname "$0")/app/run.sh" SongCases
