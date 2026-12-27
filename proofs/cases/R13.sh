#!/bin/sh
# Replays the order that breaks R13 in the spec, and its near neighbours, on the app's own import code.
exec sh "$(dirname "$0")/app/import.sh" R13
