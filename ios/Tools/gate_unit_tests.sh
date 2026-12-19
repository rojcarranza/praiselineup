#!/bin/sh
# Runs the unit tests for the gate (.no-mistakes.yaml), on a simulator copy of the gate's own: gate_unit_tests.sh
#
# The unit tests run inside the app. On a simulator another run uses at the same time, that run's own app can come to the front and leave
# this one in the background, where ScreenAwakeTests rightly finds auto-lock back on. So each gate copies `PL-gate iPhone 18 Pro`, which
# make_gate_simulator.sh makes once, and runs its tests on the copy.
#
# The test picker (baseline tests) runs this script once for each run it plans, up to one for each edited test file. Copying a simulator,
# booting it and building the app costs about 53 of a run's 75 seconds, so the runs of one gate share the copy and the build; each
# run still boots the copy. The gate is the
# `baseline tests` process above this script (`baseline gate` runs the picker through one); its process id names the one simulator copy
# and the one build marker. The first run builds (build-for-testing) and later runs only test (test-without-building) on the same copy,
# which each run first erases, so every run starts with the app's data fresh and the alone runs still prove a test leans on no other.
# The copy is shut down between runs and deleted, with its marker, by the next run that finds its gate gone. A run with no such gate
# above it, such as one by hand or the nightly run's, is its own gate: one `xcodebuild test`, and its copy is deleted when it ends.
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

# Whether process $1 is `baseline tests`: the program itself, or an interpreter running a path that ends in /baseline. The whole command
# line is matched, not split into words, because a path may hold a space, such as under a folder named Application Support. A shell
# started with -c holds its command text in its line, which may name baseline tests (a commit message does), so a line with -c before
# the program is no gate; the picker's own `sh -c` wrapper is no loss, since its baseline child is the nearer ancestor.
is_gate() {
  cmd=$(ps -o command= -p "$1" 2> /dev/null)
  case $cmd in
    "baseline tests"*) return 0 ;;
    *"/baseline tests"*)
      case ${cmd%%/baseline tests*} in *" -c "*) return 1 ;; esac
      return 0 ;;
  esac
  return 1
}

# The gate above this run: the nearest ancestor that is one (`baseline gate` runs its own tests beside the picker's, which are no gate's). Without one this run is its own gate.
owner=
pid=$$
while parent=$(ps -o ppid= -p "$pid" 2> /dev/null | tr -d ' ') && [ "${parent:-0}" -gt 1 ]; do
  if is_gate "$parent"; then owner=$parent; break; fi
  pid=$parent
done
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
# The copy is shut down, so it can be erased: the app installs over the last run's data otherwise.
xcrun simctl shutdown "$udid" 2> /dev/null
xcrun simctl erase "$udid" || exit 1
if [ ! -f "$marker" ]; then
  xcodebuild -project ios/PraiseLineup.xcodeproj -scheme PraiseLineup -destination "$destination" build-for-testing || exit 1
  : > "$marker"
fi
xcodebuild -project ios/PraiseLineup.xcodeproj -scheme PraiseLineup -destination "$destination" "$@" test-without-building
exit $?
