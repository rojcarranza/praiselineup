#!/bin/sh
# Makes the simulator the gate's unit test runs are copied from, `PE-gate iPhone 18 Pro`, when it is not there yet: make_gate_simulator.sh
#
# gate_unit_tests.sh copies this simulator for each gate run and tests on the copy, so nothing runs on this one.
#
# A new simulator has no App Store sandbox account. Its first test purchase makes one, then asks to sign in to it and waits for an answer that
# never comes; later purchases go through without asking, across reboots and on copies too. So the new simulator first runs PlusTests with a
# one-minute limit per test, which takes that question, then runs them again and only takes the gate's name once every one passes.
set -u

name='PE-gate iPhone 18 Pro'
made() { xcrun simctl list devices available | grep -qF " $name ("; }
made && exit 0

cd "$(dirname "$0")/../.." || exit 1
# A run cut short leaves a half-made simulator behind, named with the process id of the run making it. Delete those whose run has gone;
# another run may still be making one.
xcrun simctl list devices | sed -n 's/^ *PE-gate making \([0-9]*\) iPhone 18 Pro (\([0-9A-F-]*\)).*/\1 \2/p' | while read -r pid old; do
  kill -0 "$pid" 2> /dev/null || { xcrun simctl shutdown "$old" 2> /dev/null; xcrun simctl delete "$old"; }
done

udid=$(xcrun simctl create "PE-gate making $$ iPhone 18 Pro" 'iPhone 18 Pro') || exit 1
log=$(mktemp -t pe-gate) || exit 1
plus_tests() {
  xcodebuild -project ios/PraiseEverywhere.xcodeproj -scheme PraiseEverywhere -destination "platform=iOS Simulator,id=$udid" \
    -test-timeouts-enabled YES -default-test-execution-time-allowance 60 -only-testing:PraiseEverywhereTests/PlusTests test >> "$log" 2>&1
}
echo "Making $name ($udid); its log is $log"

plus_tests
# Shutting down closes the sign-in question the first purchase left on screen.
xcrun simctl shutdown "$udid"
if ! plus_tests; then
  xcrun simctl shutdown "$udid" 2> /dev/null
  xcrun simctl delete "$udid"
  echo "PlusTests still fail on a new simulator, so the gate has none to copy: see $log" >&2
  exit 1
fi
xcrun simctl shutdown "$udid"
# Another run may have made one meanwhile; its copies are as good.
if made; then
  xcrun simctl delete "$udid"
  exit 0
fi
xcrun simctl rename "$udid" "$name" || exit 1
echo "Made $name"
