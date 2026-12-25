#!/bin/sh
# Runs the unit tests on a simulator of the run's own: gate_unit_tests.sh
#
# The unit tests run inside the app. On a simulator another run uses at the same time, that run's own app can come to the front and leave
# this one in the background, where ScreenAwakeTests rightly finds auto-lock back on. So each run copies `PL-gate iPhone 18 Pro`, which
# make_gate_simulator.sh makes once, runs the tests on the copy and deletes the copy at the end. A fresh copy also gives every run fresh
# app data, so a run alone still proves a test leans on no other test's setup.
#
# A run that starts while the Mac sleeps runs in a dark wake, the short wake the Mac takes for background work. The idle-sleep assertion
# xcodebuild holds while it tests does not keep a dark wake going, so the Mac kept going back to sleep and the tests took over an hour.
# So the run holds a system-sleep assertion (-s, which macOS honours only on power; -i keeps idle sleep away on battery) until it ends,
# for two hours at most, so a run that hangs cannot keep the Mac awake all night.
#
# Extra arguments go to xcodebuild: tsan_unit_tests.sh passes -enableThreadSanitizer YES for the nightly run, and -only-testing:PraiseLineupTests/<class> runs
# one class. Without an
# -only-testing argument the run takes the whole PraiseLineupTests target; with one, only what it names, since xcodebuild runs the union.
#
# The local packages in ios/Packages test on the Mac with `swift test`, with no app and no simulator (package_tests.py). An -only-testing
# argument that names a package's test target, such as -only-testing:DomainTests/PadTests, goes there instead of to xcodebuild, and a run
# whose arguments name only packages copies no simulator and builds no app. A run with no -only-testing argument runs every package's
# tests and then the whole PraiseLineupTests target. Under -enableThreadSanitizer YES the packages build with --sanitize thread too.
# The exit status is 0 only when both the packages' run and the app's passed, xcodebuild's own (65 for a failed test) when only the
# app's failed, and otherwise 1: tsan_unit_tests.sh reads from it that nothing but the app's tests failed.
# The app's run also fails, with 65, when xcodebuild exits 0 but started a test process again: a process that dies before xcodebuild
# has heard which test started fails no test (Xcode 27.3).
#
# Each test may run PL_TEST_TIME_ALLOWANCE seconds, 60 by default: a unit test stays in memory, so one that takes longer hangs.
# xcodebuild rounds the allowance up to whole minutes; package_tests.py holds a package's test to the seconds as given. 0 sets no limit,
# which tsan_unit_tests.sh asks for: the Thread Sanitizer slows every test by a factor no fixed allowance fits, and the nightly run bounds
# the whole stage instead.
set -u

caffeinate -i -s -t 7200 -w $$ < /dev/null > /dev/null 2>&1 &

cd "$(dirname "$0")/../.." || exit 1

# The package arguments are gathered apart; every other argument is kept, in its order, for xcodebuild. The names in them hold no space.
packages=
app_only=
everything=yes
tsan=
n=$#
for arg in "$@"; do
  case $arg in
    -only-testing:*)
      everything=
      target=${arg#-only-testing:}
      target=${target%%/*}
      if [ "${target%Tests}" != "$target" ] && [ -d "ios/Packages/${target%Tests}/Tests" ]; then
        packages="$packages $arg"
        continue
      fi
      app_only=yes ;;
    -enableThreadSanitizer) tsan=yes ;;
  esac
  set -- "$@" "$arg"
done
shift "$n"

# The slow tests the run takes (slow_tests.py): those of the code the branch changes, unless the caller names them.
export TEST_RUNNER_PL_SLOW_TESTS="${TEST_RUNNER_PL_SLOW_TESTS-$(python3 ios/Tools/slow_tests.py)}"

limit=${PL_TEST_TIME_ALLOWANCE:-60}
status=0
if [ -n "$everything" ] || [ -n "$packages" ]; then
  # shellcheck disable=SC2086 # split on purpose: one word for each package argument
  python3 ios/Tools/package_tests.py --limit "$limit" ${tsan:+--sanitize thread} $packages || status=1
fi
[ -n "$everything" ] || [ -n "$app_only" ] || exit "$status"

sh ios/Tools/make_gate_simulator.sh || exit 1
sh ios/Tools/build_in_checkout.sh || exit 1

# A run cut short leaves its copy behind, named with the run's process id: delete those whose process has gone.
xcrun simctl list devices | sed -n 's/^ *PL-gate run \([0-9]*\) iPhone 18 Pro (\([0-9A-F-]*\)).*/\1 \2/p' | while read -r pid old; do
  kill -0 "$pid" 2> /dev/null || { xcrun simctl shutdown "$old" 2> /dev/null; xcrun simctl delete "$old"; }
done

source=$(xcrun simctl list devices available | sed -n 's/^ *PL-gate iPhone 18 Pro (\([0-9A-F-]*\)).*/\1/p' | head -n 1)
# Only a shut-down simulator can be copied, and no run boots this one.
xcrun simctl shutdown "$source" 2> /dev/null
udid=$(xcrun simctl clone "$source" "PL-gate run $$ iPhone 18 Pro") || exit 1
scratch=
trap 'xcrun simctl shutdown "$udid" 2> /dev/null; xcrun simctl delete "$udid"; rm -rf "$scratch"' EXIT
trap 'exit 1' HUP INT TERM

[ "$limit" = 0 ] && limit=
target=
[ -n "$everything" ] && target=-only-testing:PraiseLineupTests
destination="platform=iOS Simulator,id=$udid"
set -- ${limit:+-test-timeouts-enabled YES -default-test-execution-time-allowance "$limit"} ${target:+"$target"} "$@"
scratch=$(mktemp -d) || exit 1
# Into a pipe xcodebuild would otherwise hold its output back in blocks, and a run by hand would show nothing for minutes.
{ NSUnbufferedIO=YES xcodebuild -project ios/PraiseLineup.xcodeproj -scheme PraiseLineup -destination "$destination" "$@" test
  echo $? > "$scratch/status"; } 2>&1 | tee "$scratch/log"
app_status=$(cat "$scratch/status" 2> /dev/null || echo 1)
if [ "$app_status" -eq 0 ] && grep -q "Restarting after unexpected exit" "$scratch/log"; then
  echo "error: a test process died and xcodebuild counted no failed test; the crash is above \"Restarting after unexpected exit\"."
  app_status=65
fi
[ "$status" -eq 0 ] && status=$app_status
exit "$status"
