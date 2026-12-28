#!/bin/sh
# Answers R22's cases with the app's own sign-in, store and analytics code, reading each request it sends (app/Sources/R22Cases).
# With one thread for Swift's background tasks they start in order, which is how the program knows that a signal had its turn to leave.
LIBDISPATCH_COOPERATIVE_POOL_STRICT=1 exec sh "$(dirname "$0")/app/run.sh" R22Cases
