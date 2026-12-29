#!/bin/sh
# Answers R27's cases with the app's own store, reminder and push code: one pretend phone a case, with a stand-in for the system that keeps the
# planned reminders (app/Sources/R27Cases).
exec sh "$(dirname "$0")/app/run.sh" R27Cases
