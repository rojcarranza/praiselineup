#!/bin/sh
# The unit tests under the Thread Sanitizer, for the nightly run: tsan_unit_tests.sh
#
# Same simulator copy and sleep assertion as gate_unit_tests.sh, with -enableThreadSanitizer YES. The app and its unit
# tests build in Swift 6 language mode, so the compiler already refuses data races it can see; this run catches the ones it cannot, at run
# time, such as in state marked nonisolated(unsafe) or @unchecked Sendable. It is slower than a plain unit test run.
# A reported race fails the run, and so does any crash of the app. No single test has a time limit here; the full run bounds the whole stage.
# Extra arguments go to xcodebuild: the nightly run passes -resultBundlePath, so its summary counts every test, those a race report crashed too.
#
# Xcode's sanitizer can crash by a bug of its own, which fails the test it ends (issue #1318; sanitizer_crash.py names the bug, the fix
# that ends it, and when to remove this). xcodebuild runs the other tests in a new process, so only that test is lost. A run that failed
# only by that crash is still run again whole, on a fresh simulator copy, and the last run's result is the script's: xcodebuild can name
# the test before the one that crashed, so running only the named one could miss the test that never ended. A third crash fails the
# script: the full run's 9000 seconds a stage hold three runs of about 35 minutes. It takes the result bundle to tell, so a run without
# -resultBundlePath is not run again. A crashed run's bundle is kept beside the last one's, as <name>-sanitizer-crash-<n>.xcresult.
set -u

cd "$(dirname "$0")/../.." || exit 1
export PL_TEST_TIME_ALLOWANCE=0
# The full run takes every slow test, whatever changed (slow_tests.py).
export TEST_RUNNER_PL_SLOW_TESTS=all

bundle=
previous=
for arg in "$@"; do
  [ "$previous" = -resultBundlePath ] && bundle=$arg
  previous=$arg
done

scratch=$(mktemp -d) || exit 1
trap 'rm -rf "$scratch"' EXIT
trap 'exit 1' HUP INT TERM

run=1
while :; do
  # A new file each time: sanitizer_crash.py takes its birth for the start of the run.
  log=$scratch/run-$run.log
  { sh ios/Tools/gate_unit_tests.sh -enableThreadSanitizer YES "$@"; echo $? > "$scratch/run-$run.status"; } 2>&1 | tee "$log"
  status=$(cat "$scratch/run-$run.status" 2> /dev/null || echo 1)
  # xcodebuild exits 0 although the app's process died, when that was before it heard which test had started: it runs that test again and
  # fails none. The run still failed.
  [ "$status" -eq 0 ] && grep -q "Restarting after unexpected exit" "$log" && status=65
  # 65 is xcodebuild's status for a failed test, and gate_unit_tests.sh gives it only when the packages' tests passed.
  { [ "$status" -eq 65 ] && [ -n "$bundle" ]; } || exit "$status"
  python3 -I ios/Tools/sanitizer_crash.py "$log" "$bundle" || exit "$status"
  if [ "$run" -eq 3 ]; then
    echo "It crashed in each of the 3 runs, so the failure stands."
    exit "$status"
  fi
  mv "$bundle" "${bundle%.xcresult}-sanitizer-crash-$run.xcresult" || exit "$status"
  run=$((run + 1))
  echo "Running every test again, run $run of at most 3."
done
