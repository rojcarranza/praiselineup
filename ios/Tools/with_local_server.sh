#!/bin/sh
# Runs a command with a server of its own: with_local_server.sh <command> [arguments]
#
# The live sync tests (SyncLiveTests), the first-run UI tests (FirstRunUITests), the lineup-server UI tests (LineupServerGroupUITests)
# and the two-device journey (TwoDeviceJourney) need a real server. They must never use the shared test server, which holds the church's real songs, and two
# runs must never meet. So this script starts the backend's server on a free port of 127.0.0.1, against a database made for this run alone in the
# backend's test Postgres (docker container praiselineup-test-pg, started if it is not running). The database is migrated before the server
# starts, so the command's first request finds every table.
# The backend is the commit ios/Tools/backend-commit pins, checked out into a scratch clone of its own from the clone PL_BACKEND_SOURCE
# (default ~/Dev/github.com/rojcarranza/praiselineup-backend), so the Mac's clone being behind or on another branch changes nothing.
# PL_BACKEND_DIR names a checkout to run as it is instead. It runs the command with the server's
# address in TEST_RUNNER_PL_SYNC_SERVER, TEST_RUNNER_PL_FIRSTRUN_SERVER, TEST_RUNNER_PL_LINEUP_SERVER and TEST_RUNNER_PL_JOURNEY_SERVER,
# then stops the server and drops the database, whatever the command did, and exits with the command's status.
# The server's log is written to the file PL_SERVER_LOG names, which stays. Without it the log is a temporary file, kept and named only
# when the command fails: a server test's failure often cannot be explained without it.
#
# TEST_RUNNER_PL_LINEUP_SERVER is the address of slow_proxy.py in front of the server, and TEST_RUNNER_PL_SLOW_RULES its rules file, for
# the slow-connection tests of LineupServerGroupUITests; with no rule the proxy forwards every request unchanged.
#
#   sh ios/Tools/with_local_server.sh xcodebuild -project ios/PraiseLineup.xcodeproj -scheme PraiseLineup \
#     -destination 'platform=iOS Simulator,id=<udid>' -only-testing:PraiseLineupTests/SyncLiveTests test
#   sh ios/Tools/with_local_server.sh sh -c 'echo $TEST_RUNNER_PL_SYNC_SERVER'
set -u

[ "$#" -gt 0 ] || { echo "usage: with_local_server.sh <command> [arguments]" >&2; exit 2; }
here=$(cd "$(dirname "$0")" && pwd)
sh "$here/build_in_checkout.sh" || exit 1
if [ -n "${PL_BACKEND_DIR:-}" ]; then
  # A checkout named by the caller (the nightly run's own checkout of origin/main, a backend change under test) is run as it is.
  backend="$PL_BACKEND_DIR"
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
else
  # Without PL_BACKEND_DIR the server is the backend at the commit this repository pins (ios/Tools/backend-commit), checked out into a
  # scratch clone of its own, so what the Mac's clone holds (behind, ahead, on a branch of its own work) cannot change a run.
  pin_file="${PL_BACKEND_PIN_FILE:-$here/backend-commit}"
  pinned=$(grep -E '^[0-9a-f]{40}$' "$pin_file" 2> /dev/null | head -n 1)
  [ -n "$pinned" ] || { echo "$pin_file names no backend commit (a line of 40 hex digits)." >&2; exit 1; }
  source_clone="${PL_BACKEND_SOURCE:-$HOME/Dev/github.com/rojcarranza/praiselineup-backend}"
  backend="${PL_BACKEND_CHECKOUTS:-$HOME/Library/Caches/PraiseLineup/backend-checkouts}/$pinned"
  if [ "$(git -C "$backend" rev-parse HEAD 2> /dev/null)" != "$pinned" ]; then
    [ -d "$source_clone/.git" ] || [ -f "$source_clone/HEAD" ] || { echo "The backend is not cloned at $source_clone. Set PL_BACKEND_SOURCE to a clone of it." >&2; exit 1; }
    # A fetch only adds the backend's objects to the clone; its checkout and branches stay as they are.
    git -C "$source_clone" cat-file -e "$pinned^{commit}" 2> /dev/null || git -C "$source_clone" fetch --quiet origin || echo "Could not fetch the backend's origin." >&2
    git -C "$source_clone" cat-file -e "$pinned^{commit}" 2> /dev/null || { echo "The backend clone $source_clone does not hold the pinned commit $pinned." >&2; exit 1; }
    rm -rf "$backend"
    mkdir -p "$(dirname "$backend")" || exit 1
    if ! { git clone --quiet --no-checkout "$source_clone" "$backend" && git -C "$backend" checkout --quiet --detach "$pinned"; }; then
      rm -rf "$backend"
      echo "Could not check out the pinned backend commit $pinned." >&2
      exit 1
    fi
  else
    # A reused checkout starts clean: a build can rewrite Package.resolved.
    git -C "$backend" reset --quiet --hard "$pinned" && git -C "$backend" clean --quiet -fd
  fi
  [ -f "$backend/Package.swift" ] || { echo "The pinned backend commit $pinned has no Package.swift." >&2; exit 1; }
  echo "Backend $pinned, the commit ios/Tools/backend-commit pins, checked out in $backend" >&2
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
log="${PL_SERVER_LOG:-$(mktemp -t pl-local-server)}"
pid=""
proxy_pid=""
slow=""
cleanup() {
  status=$?
  [ -z "$proxy_pid" ] || { kill "$proxy_pid" 2> /dev/null; wait "$proxy_pid" 2> /dev/null; }
  [ -z "$slow" ] || rm -rf "$slow"
  [ -z "$pid" ] || { kill "$pid" 2> /dev/null; wait "$pid" 2> /dev/null; }
  docker exec praiselineup-test-pg dropdb -U pl --if-exists "$db" > /dev/null 2>&1
  [ -z "${PL_SERVER_LOG:-}" ] || return 0
  if [ -n "$pid" ] && [ "$status" -ne 0 ]; then echo "The server's log is kept in $log" >&2; else rm -f "$log"; fi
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

# The build keeps its packages and artifacts in a scratch folder that outlives the backend checkout. The full run builds from a
# fresh checkout each time, whose own .build is empty, so a build there fetched every package from GitHub again and failed or hung
# whenever GitHub did not answer, although no package had changed. In the shared folder the packages stay, and with an unchanged
# Package.resolved nothing is fetched. The build also has a time limit, so a build that hangs on the network ends instead of holding
# the run that waits for this server.
scratch="${PL_SERVER_SCRATCH:-$HOME/Library/Caches/PraiseLineup/server-build}"
mkdir -p "$scratch" || { echo "Cannot make the server's build folder $scratch." >&2; exit 1; }
build_limit="${PL_SERVER_BUILD_SECONDS:-1200}"
# python3 runs the build in a session of its own, so the time limit and a stop of this script end swift-build and every compiler under it.
# exec makes it the background process itself, which the trap below signals.
bound_build() {
  exec python3 -I -c '
import subprocess, sys
sys.path.append(sys.argv[1])
from end_session import end_session, exit_when_stopped
limit, cwd, argv = int(sys.argv[2]), sys.argv[3], sys.argv[4:]
exit_when_stopped()
child = subprocess.Popen(argv, cwd=cwd, start_new_session=True)
try:
    sys.exit(child.wait(timeout=limit))
except subprocess.TimeoutExpired:
    print("swift build stopped after %d seconds" % limit, file=sys.stderr)
    sys.exit(124)
finally:
    end_session(child)
' "$here" "$build_limit" "$backend" "$@"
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
# OwnerAdminUITests, LicensedCatalogUITests and the catalog key test of SyncLiveTests sign in as the owner: TEST_RUNNER_PL_OWNER_ID, when set,
# is the id the server treats as the owner (the test sign-in stores "test:<id>"), and the command still gets it for the tests. Without it the
# owner is a new id, which the command finds in PL_SERVER_OWNER: same_answers.py blocks groups as the owner, and those tests go on being skipped.
owner="${TEST_RUNNER_PL_OWNER_ID:-owner-of-$db}"
database="postgres://pl:pl@localhost:55432/$db"
# The backend's main.swift does not wait for the migrations `serve` starts, so /health answers while tables are still missing. `migrate`
# returns only when they are done, which leaves `serve` none to run.
DATABASE_URL="$database" "$bin" migrate --yes --env staging > "$log" 2>&1 &
pid=$!
wait "$pid" || { cat "$log" >&2; echo "The database did not migrate." >&2; exit 1; }
# GET /version names the commit of the checkout, so a command can say which server it ran.
commit=$(git -C "$backend" rev-parse HEAD 2> /dev/null || echo unknown)
env OWNER_APPLE_USER_ID="test:$owner" GIT_COMMIT="$commit" DATABASE_URL="$database" "$bin" serve --env staging --hostname 127.0.0.1 --port "$port" >> "$log" 2>&1 &
pid=$!
url="http://127.0.0.1:$port"
tries=0
until curl -fsS --max-time 2 "$url/health" > /dev/null 2>&1; do
  tries=$((tries + 1))
  if [ "$tries" -ge 60 ] || ! kill -0 "$pid" 2> /dev/null; then cat "$log" >&2; echo "The local server did not start." >&2; exit 1; fi
  sleep 1
done
echo "Local server $url on database $db"

slow="$(mktemp -d -t pl-slow-proxy)" || exit 1
: > "$slow/rules.txt"
proxy_port=$(python3 -c 'import socket; s = socket.socket(); s.bind(("127.0.0.1", 0)); print(s.getsockname()[1])')
python3 -I "$here/slow_proxy.py" "$proxy_port" "$port" "$slow/rules.txt" > /dev/null 2> "$slow/proxy.log" &
proxy_pid=$!
proxy="http://127.0.0.1:$proxy_port"
tries=0
until curl -fsS --max-time 2 "$proxy/health" > /dev/null 2>&1; do
  tries=$((tries + 1))
  if [ "$tries" -ge 60 ] || ! kill -0 "$proxy_pid" 2> /dev/null; then cat "$slow/proxy.log" >&2; echo "The slow proxy did not start." >&2; exit 1; fi
  sleep 1
done

PL_SERVER_OWNER="$owner" TEST_RUNNER_PL_SYNC_SERVER="$url" TEST_RUNNER_PL_FIRSTRUN_SERVER="$url" TEST_RUNNER_PL_LINEUP_SERVER="$proxy" TEST_RUNNER_PL_SLOW_RULES="$slow/rules.txt" TEST_RUNNER_PL_JOURNEY_SERVER="$url" "$@"
