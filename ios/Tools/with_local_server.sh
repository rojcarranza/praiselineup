#!/bin/sh
# Runs a command with a server of its own: with_local_server.sh <command> [arguments]
#
# The live sync tests (SyncLiveTests), the first-run UI tests (FirstRunUITests), the lineup-server UI tests (LineupServerChurchUITests)
# and the two-device journey (TwoDeviceJourney) need a real server. They must never use the shared test server, which holds the church's real songs, and two
# runs must never meet. So this script starts the backend's server (its checkout is PE_BACKEND_DIR, default
# ~/Dev/github.com/rojcarranza/play-skillfully-backend) on a free port of 127.0.0.1, against a database made for this run alone in the
# backend's test Postgres (docker container pe-test-pg, started if it is not running). It runs the command with the server's
# address in TEST_RUNNER_PE_SYNC_SERVER, TEST_RUNNER_PE_FIRSTRUN_SERVER, TEST_RUNNER_PE_LINEUP_SERVER and TEST_RUNNER_PE_JOURNEY_SERVER,
# then stops the server and drops the database, whatever the command did, and exits with the command's status.
#
#   sh ios/Tools/with_local_server.sh xcodebuild -project ios/PraiseEverywhere.xcodeproj -scheme PraiseEverywhere \
#     -destination 'platform=iOS Simulator,id=<udid>' -only-testing:PraiseEverywhereTests/SyncLiveTests test
#   sh ios/Tools/with_local_server.sh sh -c 'echo $TEST_RUNNER_PE_SYNC_SERVER'
set -u

[ "$#" -gt 0 ] || { echo "usage: with_local_server.sh <command> [arguments]" >&2; exit 2; }
backend="${PE_BACKEND_DIR:-$HOME/Dev/github.com/rojcarranza/play-skillfully-backend}"
[ -f "$backend/Package.swift" ] || { echo "The backend is not at $backend. Set PE_BACKEND_DIR to its folder." >&2; exit 1; }
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"
export PATH="$HOME/.rd/bin:$PATH"
command -v docker > /dev/null || { echo "docker is not installed, so there is no Postgres to make a database in." >&2; exit 1; }

db="pe_live_$$_$(date +%s)"
log="$(mktemp -t pe-local-server)"
pid=""
cleanup() {
  [ -z "$pid" ] || { kill "$pid" 2> /dev/null; wait "$pid" 2> /dev/null; }
  docker exec pe-test-pg dropdb -U pe --if-exists "$db" > /dev/null 2>&1
  rm -f "$log"
}
trap cleanup EXIT
trap 'exit 130' HUP INT TERM

sh "$backend/scripts/test-db.sh" > /dev/null 2>&1
tries=0
until docker exec pe-test-pg pg_isready -q -h localhost -U pe; do
  tries=$((tries + 1))
  [ "$tries" -lt 30 ] || { echo "The test Postgres did not start." >&2; exit 1; }
  sleep 1
done
docker exec pe-test-pg createdb -U pe "$db" || exit 1

(cd "$backend" && swift build --product Run) > "$log" 2>&1 || { cat "$log" >&2; echo "The server did not build." >&2; exit 1; }
bin="$(cd "$backend" && swift build --product Run --show-bin-path)/Run"

# A free port, asked of the system, so two runs never share one. --env staging is the one that has the test-only sign-in.
port=$(python3 -c 'import socket; s = socket.socket(); s.bind(("127.0.0.1", 0)); print(s.getsockname()[1])')
DATABASE_URL="postgres://pe:pe@localhost:55432/$db" "$bin" serve --env staging --hostname 127.0.0.1 --port "$port" > "$log" 2>&1 &
pid=$!
url="http://127.0.0.1:$port"
tries=0
until curl -fsS --max-time 2 "$url/health" > /dev/null 2>&1; do
  tries=$((tries + 1))
  if [ "$tries" -ge 60 ] || ! kill -0 "$pid" 2> /dev/null; then cat "$log" >&2; echo "The local server did not start." >&2; exit 1; fi
  sleep 1
done
echo "Local server $url on database $db"

TEST_RUNNER_PE_SYNC_SERVER="$url" TEST_RUNNER_PE_FIRSTRUN_SERVER="$url" TEST_RUNNER_PE_LINEUP_SERVER="$url" TEST_RUNNER_PE_JOURNEY_SERVER="$url" "$@"
