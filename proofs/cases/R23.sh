#!/bin/sh
# Answers R23's cases with the app's own store, settings, lookups and erase code: one pretend phone a case (app/Sources/R23Cases).
exec sh "$(dirname "$0")/app/run.sh" R23Cases
