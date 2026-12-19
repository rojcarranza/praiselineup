#!/bin/sh
# Runs the unit tests for the gate (.no-mistakes.yaml), on a simulator of the run's own: gate_unit_tests.sh
#
# The unit tests run inside the app. On a simulator another run uses at the same time, that run's own app can come to the front and leave
# this one in the background, where ScreenAwakeTests rightly finds auto-lock back on. So each run copies `PL-gate iPhone 18 Pro`, which
# make_gate_simulator.sh makes once, runs the tests on the copy and deletes the copy at the end.
#
# The test picker (baseline tests) runs this script once for each run it plans, up to one for each edited test file, and each run used
# to copy a simulator, boot it and build the app, about 53 of 75 seconds. So the runs of one gate share their setup. The gate is the
# `baseline tests` or `baseline gate` process above this script (PL_GATE_OWNER names another process, for a test); its process id names
# the one simulator copy and the one build marker, so the first run builds (build-for-testing) and later runs only test
# (test-without-building) on the same copy. The copy is shut down between runs and deleted, with its marker, by the next run
# that finds its gate gone. A run with no such gate above it, such as one by hand or the nightly run's, is its own gate: one
# `xcodebuild test`, and its copy is deleted when it ends.
#
# A run that starts while the Mac sleeps runs in a dark wake, the short wake the Mac takes for background work. The idle-sleep assertion
# xcodebuild holds while it tests does not keep a dark wake going, so the Mac kept going back to sleep and the tests took over an hour.
# So the run holds a system-sleep assertion (-s, which macOS honours only on power; -i keeps idle sleep away on battery) until it ends,
# for two hours at most, so a run that hangs cannot keep the Mac awake all night.
#
# Extra arguments go to xcodebuild: tsan_unit_tests.sh passes -enableThreadSanitizer YES for the nightly run, and the test picker
# (baseline tests, .baseline/profile.json) passes -only-testing:PraiseLineupTests/<class> for the classes a change reaches. Without an
# -only-testing argument the run takes the whole PraiseLineupTests target; with one, only what it names, since xcodebuild runs the union.
#
# Each test may run PL_TEST_TIME_ALLOWANCE seconds, 60 by default: a unit test stays in memory, so one that takes longer hangs.
# xcodebuild rounds the allowance up to whole minutes. 0 sets no limit, which tsan_unit_tests.sh asks for: the Thread Sanitizer slows
# every test by a factor no fixed allowance fits, and the nightly run bounds the whole stage instead.
set -u

caffeinate -i -s -t 7200 -w $$ < /dev/null > /dev/null 2>&1 &

cd "$(dirname "$0")/../.." || exit 1
sh ios/Tools/make_gate_simulator.sh || exit 1

# Whether process $1 is `baseline tests` or `baseline gate`. Only the program's own words count: another program's arguments may name
# baseline and a gate, such as an agent's skill list. A function, so its `set --` leaves this script's arguments alone.
is_gate() {
  set -f
  # shellcheck disable=SC2046 # the words are split on purpose
  set -- $(ps -o command= -p "$1" 2> /dev/null)
  set +f
  [ "${1##*/}" = baseline ] || { [ $# -gt 1 ] && [ "${2##*/}" = baseline ] && shift; }
  [ "${1##*/}" = baseline ] && { [ "${2:-}" = tests ] || [ "${2:-}" = gate ]; }
}

# The gate above this run: the nearest ancestor that is one. Without one this run is its own gate.
owner=${PL_GATE_OWNER:-}
if [ -z "$owner" ]; then
  pid=$$
  while parent=$(ps -o ppid= -p "$pid" 2> /dev/null | tr -d ' ') && [ "${parent:-0}" -gt 1 ]; do
    if is_gate "$parent"; then owner=$parent; break; fi
    pid=$parent
  done
fi
shared=1
[ -n "$owner" ] || { owner=$$; shared=; }
builds=${TMPDIR:-/tmp}/PL-gate-build
mkdir -p "$builds"

# A run cut short leaves its copy and built-marker behind, named with its gate's process id: delete those whose gate has gone.
xcrun simctl list devices | sed -n 's/^ *PL-gate run \([0-9]*\) iPhone 18 Pro (\([0-9A-F-]*\)).*/\1 \2/p' | while read -r pid old; do
  kill -0 "$pid" 2> /dev/null || { xcrun simctl shutdown "$old" 2> /dev/null; xcrun simctl delete "$old"; }
done
for marker in "$builds"/*; do
  [ -f "$marker" ] || continue
  kill -0 "${marker##*/}" 2> /dev/null || rm -f "$marker"
done

name="PL-gate run $owner iPhone 18 Pro"
udid=$(xcrun simctl list devices available | sed -n "s/^ *PL-gate run $owner iPhone 18 Pro (\\([0-9A-F-]*\\)).*/\\1/p" | head -n 1)
if [ -z "$udid" ]; then
  source=$(xcrun simctl list devices available | sed -n 's/^ *PL-gate iPhone 18 Pro (\([0-9A-F-]*\)).*/\1/p' | head -n 1)
  # Only a shut-down simulator can be copied, and no gate run boots this one.
  xcrun simctl shutdown "$source" 2> /dev/null
  udid=$(xcrun simctl clone "$source" "$name") || exit 1
fi
if [ -n "$shared" ]; then
  trap 'xcrun simctl shutdown "$udid" 2> /dev/null' EXIT
else
  trap 'xcrun simctl shutdown "$udid" 2> /dev/null; xcrun simctl delete "$udid"' EXIT
fi
trap 'exit 1' HUP INT TERM

limit=${PL_TEST_TIME_ALLOWANCE:-60}
[ "$limit" = 0 ] && limit=
target=-only-testing:PraiseLineupTests
for arg in "$@"; do
  case "$arg" in -only-testing:*) target= ;; esac
done
destination="platform=iOS Simulator,id=$udid"
set -- ${limit:+-test-timeouts-enabled YES -default-test-execution-time-allowance "$limit"} ${target:+"$target"} "$@"
if [ -z "$shared" ]; then
  xcodebuild -project ios/PraiseLineup.xcodeproj -scheme PraiseLineup -destination "$destination" "$@" test
  exit $?
fi

# The build goes to the project's usual derived data, so it stays incremental from one gate to the next; the marker says this gate built.
marker=$builds/$owner
if [ ! -f "$marker" ]; then
  xcodebuild -project ios/PraiseLineup.xcodeproj -scheme PraiseLineup -destination "$destination" build-for-testing || exit 1
  : > "$marker"
fi
xcodebuild -project ios/PraiseLineup.xcodeproj -scheme PraiseLineup -destination "$destination" "$@" test-without-building
exit $?
