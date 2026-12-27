#!/bin/sh
# Answers R21's cases with the app's own store, sync, stage and chart code: two pretend phones and a pretend server (app/Sources/R21Cases).
exec sh "$(dirname "$0")/app/run.sh" R21Cases
