#!/bin/sh
# Answers R19's cases with the app's own store, sign-in, sync and practice log: two pretend phones and a pretend server (app/Sources/R19Cases).
exec sh "$(dirname "$0")/app/run.sh" R19Cases
