#!/bin/sh
# Plays the order that breaks R8, and others, on the app's own code and compares each step with the spec.
exec python3 "$(dirname "$0")/follow/replay.py" R8
