#!/bin/sh
# Copies the answers the server's tests saved (backend Tests/AppTests/Contract/*.json) into the app's unit tests, which decode them
# (ContractAnswersTests). Run it after the backend records new answers (PE_RECORD_CONTRACT=1 swift test --filter SavedAnswersTests).
#   sync_contract.sh [--check] [<backend checkout>]
# --check changes nothing and exits 1 when the app's copy differs from the backend's. The checkout defaults to $PE_BACKEND, then to
# a play-skillfully-backend folder next to this repository.
set -eu
check=0
if [ "${1:-}" = "--check" ]; then check=1; shift; fi
root=$(cd "$(dirname "$0")/../.." && pwd)
backend=${1:-${PE_BACKEND:-$root/../play-skillfully-backend}}
from="$backend/Tests/AppTests/Contract"
to="$root/ios/PraiseEverywhereTests/Contract"
[ -d "$from" ] || { echo "No saved answers at $from. Pass the backend checkout, or set PE_BACKEND." >&2; exit 2; }
if [ "$check" = 1 ]; then
  diff -r "$from" "$to" && echo "The app's saved answers match the backend's."
else
  mkdir -p "$to"
  rm -f "$to"/*.json
  cp "$from"/*.json "$to"/
  echo "Copied $(ls "$to" | wc -l | tr -d ' ') saved answers into ios/PraiseEverywhereTests/Contract."
fi
