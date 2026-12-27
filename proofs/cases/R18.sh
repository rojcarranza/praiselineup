#!/bin/sh
# Runs R18's cases through the app's own note and drawing code, in ios/Packages/Domain.
set -eu
[ -n "${DEVELOPER_DIR:-}" ] || export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
at=$(cd "$(dirname "$0")" && pwd)/R18
swift build --package-path "$at" -j 4 >&2
exec "$(swift build --package-path "$at" --show-bin-path)/R18"
