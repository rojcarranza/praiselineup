#!/bin/sh
# Copies the answers the server's tests saved (backend Tests/AppTests/Contract/*.json) into the app's unit tests, which decode them
# (ContractAnswersTests), and the push payloads it saved (backend Tests/AppTests/PushPayloads/*.payload), which PushKindTests read. Run it after the backend records new answers (RECORD_CONTRACT=1 swift test --filter SavedAnswersTests).
#   sync_contract.sh [--check] [<backend checkout>]
# --check changes nothing and exits 1 when the app's copy differs from the backend's. The checkout defaults to $PL_BACKEND, then to
# a praiselineup-backend folder next to this repository.
set -eu
check=0
if [ "${1:-}" = "--check" ]; then check=1; shift; fi
root=$(cd "$(dirname "$0")/../.." && pwd)
backend=${1:-${PL_BACKEND:-$root/../praiselineup-backend}}
pushes="$backend/Tests/AppTests/PushPayloads"
pushed="$root/ios/PraiseLineupTests/PushPayloads"
[ -d "$pushes" ] || { echo "No saved push payloads at $pushes. Pass the backend checkout, or set PL_BACKEND." >&2; exit 2; }
from="$backend/Tests/AppTests/Contract"
to="$root/ios/PraiseLineupTests/Contract"
[ -d "$from" ] || { echo "No saved answers at $from. Pass the backend checkout, or set PL_BACKEND." >&2; exit 2; }
if [ "$check" = 1 ]; then
  diff -r "$from" "$to" && diff -r "$pushes" "$pushed" && echo "The app's saved answers and push payloads match the backend's."
else
  mkdir -p "$to" "$pushed"
  rm -f "$to"/*.json "$pushed"/*.payload
  cp "$from"/*.json "$to"/
  cp "$pushes"/*.payload "$pushed"/
  echo "Copied $(ls "$to" | wc -l | tr -d ' ') saved answers into ios/PraiseLineupTests/Contract and $(ls "$pushed" | wc -l | tr -d ' ') push payloads into ios/PraiseLineupTests/PushPayloads."
fi
