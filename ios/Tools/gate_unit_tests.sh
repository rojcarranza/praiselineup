#!/bin/sh
# Runs the unit tests for the gate (.no-mistakes.yaml), on a simulator of the run's own: gate_unit_tests.sh
#
# The unit tests run inside the app. On a simulator another run uses at the same time, that run's own app can come to the front and leave
# this one in the background, where ScreenAwakeTests rightly finds auto-lock back on. So each run copies `PE-gate iPhone 18 Pro`, which
# make_gate_simulator.sh makes once, runs the tests on the copy and deletes the copy at the end.
#
# A run that starts while the Mac sleeps runs in a dark wake, the short wake the Mac takes for background work. The idle-sleep assertion
# xcodebuild holds while it tests does not keep a dark wake going, so the Mac kept going back to sleep and the tests took over an hour.
# So the run holds a system-sleep assertion (-s, which macOS honours only on power; -i keeps idle sleep away on battery) until it ends,
# for two hours at most, so a run that hangs cannot keep the Mac awake all night.
#
# Extra arguments go to xcodebuild: tsan_unit_tests.sh passes -enableThreadSanitizer YES for the nightly run.
set -u

caffeinate -i -s -t 7200 -w $$ < /dev/null > /dev/null 2>&1 &

cd "$(dirname "$0")/../.." || exit 1
sh ios/Tools/make_gate_simulator.sh || exit 1

# A run cut short leaves its copy behind, named with the run's process id: delete those whose run has gone.
xcrun simctl list devices | sed -n 's/^ *PE-gate run \([0-9]*\) iPhone 18 Pro (\([0-9A-F-]*\)).*/\1 \2/p' | while read -r pid old; do
  kill -0 "$pid" 2> /dev/null || { xcrun simctl shutdown "$old" 2> /dev/null; xcrun simctl delete "$old"; }
done

source=$(xcrun simctl list devices available | sed -n 's/^ *PE-gate iPhone 18 Pro (\([0-9A-F-]*\)).*/\1/p' | head -n 1)
# Only a shut-down simulator can be copied, and no gate run boots this one.
xcrun simctl shutdown "$source" 2> /dev/null
udid=$(xcrun simctl clone "$source" "PE-gate run $$ iPhone 18 Pro") || exit 1
trap 'xcrun simctl shutdown "$udid" 2> /dev/null; xcrun simctl delete "$udid"' EXIT
trap 'exit 1' HUP INT TERM

xcodebuild -project ios/PraiseEverywhere.xcodeproj -scheme PraiseEverywhere -destination "platform=iOS Simulator,id=$udid" \
  -only-testing:PraiseEverywhereTests "$@" test
status=$?
exit $status
