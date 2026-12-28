#!/bin/sh
# Runs R18's cases through the app's own note and drawing code, in ios/Packages/Domain.
set -eu
here=$(cd "$(dirname "$0")" && pwd)
program=$(sh "$here/app/build.sh" R18 "$here/R18")
exec "$program"
