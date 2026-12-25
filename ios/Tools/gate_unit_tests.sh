#!/bin/sh
# Runs the unit tests for the gate (`baseline gate`), on a simulator of the run's own: gate_unit_tests.sh
#
# The unit tests run inside the app. On a simulator another run uses at the same time, that run's own app can come to the front and leave
# this one in the background, where ScreenAwakeTests rightly finds auto-lock back on. So each run copies `PL-gate iPhone 18 Pro`, which
# make_gate_simulator.sh makes once, runs the tests on the copy and deletes the copy at the end. A fresh copy also gives every run fresh
# app data, so a run alone still proves a test leans on no other test's setup.
#
# The test picker (baseline tests) runs this script once for each run it plans, up to one for each edited test file, and each of them
# built the app. So the runs of one gate share the build. The gate is the `baseline tests` process above
# this script (`baseline gate` runs the picker through one); its process id names a marker file in $TMPDIR/PL-gate-build. The first run
# finds no marker, builds with build-for-testing and writes it; later runs only test (test-without-building) what was built. The next run
# that finds the gate gone deletes its marker. A run with no such gate above it, such as one by hand or the nightly run's, is its own
# gate: one `xcodebuild test`.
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
# The local packages in ios/Packages test on the Mac with `swift test`, with no app and no simulator (package_tests.py). An -only-testing
# argument that names a package's test target, such as -only-testing:DomainTests/PadTests, goes there instead of to xcodebuild, and a run
# whose arguments name only packages copies no simulator and builds no app. A run with no -only-testing argument runs every package's
# tests and then the whole PraiseLineupTests target. Under -enableThreadSanitizer YES the packages build with --sanitize thread too.
# The exit status is 0 only when both the packages' run and the app's passed.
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

limit=${PL_TEST_TIME_ALLOWANCE:-60}
status=0
if [ -n "$everything" ] || [ -n "$packages" ]; then
  # shellcheck disable=SC2086 # split on purpose: one word for each package argument
  python3 ios/Tools/package_tests.py --limit "$limit" ${tsan:+--sanitize thread} $packages || status=1
fi
[ -n "$everything" ] || [ -n "$app_only" ] || exit "$status"

sh ios/Tools/make_gate_simulator.sh || exit 1
sh ios/Tools/build_in_checkout.sh || exit 1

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

# The gate above this run: the nearest ancestor that is one (`baseline gate` runs its own tests beside the picker's, which are no gate's).
gate=
pid=$$
while parent=$(ps -o ppid= -p "$pid" 2> /dev/null | tr -d ' ') && [ "${parent:-0}" -gt 1 ]; do
  if is_gate "$parent"; then gate=$parent; break; fi
  pid=$parent
done
builds=${TMPDIR:-/tmp}/PL-gate-build
mkdir -p "$builds"

# A run cut short leaves its copy behind, named with the run's process id, and a gate its marker, named with the gate's: delete those whose process has gone.
xcrun simctl list devices | sed -n 's/^ *PL-gate run \([0-9]*\) iPhone 18 Pro (\([0-9A-F-]*\)).*/\1 \2/p' | while read -r pid old; do
  kill -0 "$pid" 2> /dev/null || { xcrun simctl shutdown "$old" 2> /dev/null; xcrun simctl delete "$old"; }
done
for marker in "$builds"/*; do
  [ -f "$marker" ] || continue
  kill -0 "${marker##*/}" 2> /dev/null || rm -f "$marker"
done

source=$(xcrun simctl list devices available | sed -n 's/^ *PL-gate iPhone 18 Pro (\([0-9A-F-]*\)).*/\1/p' | head -n 1)
# Only a shut-down simulator can be copied, and no gate run boots this one.
xcrun simctl shutdown "$source" 2> /dev/null
udid=$(xcrun simctl clone "$source" "PL-gate run $$ iPhone 18 Pro") || exit 1
trap 'xcrun simctl shutdown "$udid" 2> /dev/null; xcrun simctl delete "$udid"' EXIT
trap 'exit 1' HUP INT TERM

[ "$limit" = 0 ] && limit=
target=
[ -n "$everything" ] && target=-only-testing:PraiseLineupTests
destination="platform=iOS Simulator,id=$udid"
set -- ${limit:+-test-timeouts-enabled YES -default-test-execution-time-allowance "$limit"} ${target:+"$target"} "$@"
if [ -z "$gate" ]; then
  xcodebuild -project ios/PraiseLineup.xcodeproj -scheme PraiseLineup -destination "$destination" "$@" test || status=1
  exit "$status"
fi

# The build stays in the checkout's DerivedData/ (build_in_checkout.sh), so it is incremental from one gate to the next.
marker=$builds/$gate
if [ ! -f "$marker" ]; then
  xcodebuild -project ios/PraiseLineup.xcodeproj -scheme PraiseLineup -destination "$destination" build-for-testing || exit 1
  : > "$marker"
fi
xcodebuild -project ios/PraiseLineup.xcodeproj -scheme PraiseLineup -destination "$destination" "$@" test-without-building || status=1
exit "$status"
