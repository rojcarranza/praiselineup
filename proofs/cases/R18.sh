#!/bin/sh
# Runs R18's cases through the app's own note and drawing code, in ios/Packages/Domain (app/Sources/R18Cases).
exec sh "$(dirname "$0")/app/run.sh" R18Cases
