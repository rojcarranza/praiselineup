#!/bin/sh
# Runs a command with a server of its own: with_local_server.sh <command> [arguments]
#
# The live sync tests (SyncLiveTests), the first-run UI tests (FirstRunUITests), the lineup-server UI tests (LineupServerChurchUITests)
# and the two-device journey (TwoDeviceJourney) need a real server. They must never use the shared test server, which holds the church's real songs, and two
# runs must never meet. So this script starts the backend's server (its checkout is PL_BACKEND_DIR, default
# ~/Dev/github.com/rojcarranza/praiselineup-backend) on a free port of 127.0.0.1, against a database made for this run alone in the
# backend's test Postgres (docker container praiselineup-test-pg, started if it is not running). It runs the command with the server's
# address in TEST_RUNNER_PL_SYNC_SERVER, TEST_RUNNER_PL_FIRSTRUN_SERVER, TEST_RUNNER_PL_LINEUP_SERVER and TEST_RUNNER_PL_JOURNEY_SERVER,
# then stops the server and drops the database, whatever the command did, and exits with the command's status.
#
#   sh ios/Tools/with_local_server.sh xcodebuild -project ios/PraiseLineup.xcodeproj -scheme PraiseLineup \
#     -destination 'platform=iOS Simulator,id=<udid>' -only-testing:PraiseLineupTests/SyncLiveTests test
#   sh ios/Tools/with_local_server.sh sh -c 'echo $TEST_RUNNER_PL_SYNC_SERVER'
set -u

[ "$#" -gt 0 ] || { echo "usage: with_local_server.sh <command> [arguments]" >&2; exit 2; }
backend="${PL_BACKEND_DIR:-$HOME/Dev/github.com/rojcarranza/praiselineup-backend}"
[ -f "$backend/Package.swift" ] || { echo "The backend is not at $backend. Set PL_BACKEND_DIR to its folder." >&2; exit 1; }
# A clone behind its origin lacks routes the app's tests need (the licensed catalog test failed for it as if the app were broken), so a
# clone on a branch that is behind its origin/main stops the run. A detached checkout, such as the nightly's own of origin/main, is
# tested as it is: fetching there could move origin/main past the commit the run was made to test. PL_ALLOW_STALE_BACKEND=1 tests the
# clone anyway.
if [ -z "${PL_ALLOW_STALE_BACKEND:-}" ] && git -C "$backend" symbolic-ref -q HEAD > /dev/null 2>&1; then
  git -C "$backend" fetch --quiet origin main || echo "Could not fetch the backend's origin." >&2
  behind=$(git -C "$backend" rev-list --count HEAD..origin/main 2> /dev/null || echo 0)
  [ "${behind:-0}" -eq 0 ] || { echo "The backend clone $backend is $behind commits behind its origin/main: update it, or set PL_BACKEND_DIR to another checkout, or PL_ALLOW_STALE_BACKEND=1 to test it as it is." >&2; exit 1; }
fi
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"
export PATH="$HOME/.rd/bin:$PATH"
command -v docker > /dev/null || { echo "docker is not installed, so there is no Postgres to make a database in." >&2; exit 1; }

# The test Postgres runs in Rancher Desktop's Docker engine, which does not start at login and which anyone may quit: until someone opens
# it again, Docker does not answer and every run, the nightly one included, has no server. So when Docker does not answer, start Rancher
# Desktop hidden, without changing its settings, and wait for Docker, five minutes at most. It stays running afterwards, as an opened
# Rancher Desktop does: other runs on this Mac may be using the same Postgres by then.
if ! docker info > /dev/null 2>&1; then
  [ -d "/Applications/Rancher Desktop.app" ] || { echo "Docker does not answer, so there is no Postgres to make a database in. Start its engine." >&2; exit 1; }
  echo "Docker does not answer; starting Rancher Desktop." >&2
  open -g -j -a "Rancher Desktop" || { echo "Rancher Desktop did not open." >&2; exit 1; }
  tries=0
  until docker info > /dev/null 2>&1; do
    tries=$((tries + 1))
    [ "$tries" -lt 150 ] || { echo "Rancher Desktop opened, but Docker did not answer within five minutes." >&2; exit 1; }
    sleep 2
  done
fi

db="pl_live_$$_$(date +%s)"
log="$(mktemp -t pl-local-server)"
pid=""
cleanup() {
  [ -z "$pid" ] || { kill "$pid" 2> /dev/null; wait "$pid" 2> /dev/null; }
  docker exec praiselineup-test-pg dropdb -U pl --if-exists "$db" > /dev/null 2>&1
  rm -f "$log"
}
trap cleanup EXIT
trap 'exit 130' HUP INT TERM

sh "$backend/scripts/test-db.sh" > /dev/null 2>&1
tries=0
until docker exec praiselineup-test-pg pg_isready -q -h localhost -U pl; do
  tries=$((tries + 1))
  [ "$tries" -lt 30 ] || { echo "The test Postgres did not start." >&2; exit 1; }
  sleep 1
done
docker exec praiselineup-test-pg createdb -U pl "$db" || exit 1

# The build keeps its packages and artifacts in a scratch folder that outlives the backend checkout. The nightly run builds from a
# fresh checkout each night, whose own .build is empty, so a build there fetched every package from GitHub again and failed or hung
# whenever GitHub did not answer, although no package had changed. In the shared folder the packages stay, and with an unchanged
# Package.resolved nothing is fetched. The build also has a time limit, so a build that hangs on the network ends instead of holding
# the run that waits for this server.
scratch="${PL_SERVER_SCRATCH:-$HOME/Library/Caches/PraiseLineup/server-build}"
mkdir -p "$scratch" || { echo "Cannot make the server's build folder $scratch." >&2; exit 1; }
build_limit="${PL_SERVER_BUILD_SECONDS:-1200}"
# python3 runs the build in a group of its own, so the time limit and a stop of this script end swift-build and every compiler under it.
bound_build() {
  python3 -I -c '
import os, signal, subprocess, sys
limit, cwd, argv = int(sys.argv[1]), sys.argv[2], sys.argv[3:]
child = subprocess.Popen(argv, cwd=cwd, start_new_session=True)
def stop(*_):
    try:
        os.killpg(child.pid, signal.SIGKILL)
    except ProcessLookupError:
        pass
    sys.exit(124)
signal.signal(signal.SIGTERM, stop)
try:
    sys.exit(child.wait(timeout=limit))
except subprocess.TimeoutExpired:
    print("swift build stopped after %d seconds" % limit, file=sys.stderr)
    stop()
' "$build_limit" "$backend" "$@"
}
bpid=""
trap '[ -z "$bpid" ] || kill "$bpid" 2> /dev/null; exit 130' HUP INT TERM
bound_build swift build --product Run --scratch-path "$scratch" > "$log" 2>&1 &
bpid=$!
wait "$bpid" || { cat "$log" >&2; echo "The server did not build." >&2; exit 1; }
bpid=""
trap 'exit 130' HUP INT TERM
bin="$(cd "$backend" && swift build --product Run --scratch-path "$scratch" --show-bin-path)/Run"

# A free port, asked of the system, so two runs never share one. --env staging is the one that has the test-only sign-in.
port=$(python3 -c 'import socket; s = socket.socket(); s.bind(("127.0.0.1", 0)); print(s.getsockname()[1])')
# OwnerAdminUITests and LicensedCatalogUITests sign in as the owner: TEST_RUNNER_PL_OWNER_ID, when set, is the id the server treats as the owner
# (the test sign-in stores "test:<id>"), and the command still gets it for the tests.
owner_env=""
[ -z "${TEST_RUNNER_PL_OWNER_ID:-}" ] || owner_env="OWNER_APPLE_USER_ID=test:$TEST_RUNNER_PL_OWNER_ID"
env ${owner_env:+"$owner_env"} DATABASE_URL="postgres://pl:pl@localhost:55432/$db" "$bin" serve --env staging --hostname 127.0.0.1 --port "$port" > "$log" 2>&1 &
pid=$!
url="http://127.0.0.1:$port"
tries=0
until curl -fsS --max-time 2 "$url/health" > /dev/null 2>&1; do
  tries=$((tries + 1))
  if [ "$tries" -ge 60 ] || ! kill -0 "$pid" 2> /dev/null; then cat "$log" >&2; echo "The local server did not start." >&2; exit 1; fi
  sleep 1
done
echo "Local server $url on database $db"

TEST_RUNNER_PL_SYNC_SERVER="$url" TEST_RUNNER_PL_FIRSTRUN_SERVER="$url" TEST_RUNNER_PL_LINEUP_SERVER="$url" TEST_RUNNER_PL_JOURNEY_SERVER="$url" "$@"
