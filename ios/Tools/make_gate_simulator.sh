#!/bin/sh
# Makes the simulator the gate runs the unit tests on, `PE-gate iPhone 18 Pro`, when it is not there yet: make_gate_simulator.sh
#
# The unit tests run inside the app. On a simulator another run shares, that run's own app can come to the front and leave this one in the
# background, where ScreenAwakeTests rightly finds auto-lock back on. No other run picks this simulator, so nothing else comes to its front.
#
# A new simulator has no App Store sandbox account. Its first test purchase makes one, then asks to sign in to it and waits for an answer that
# never comes; later purchases go through without asking, across reboots too. So the new simulator first runs PlusTests with a one-minute
# limit per test, which takes that question, then runs them again and only takes the gate's name once every one passes.
set -u

name='PE-gate iPhone 18 Pro'
making='PE-gate-making iPhone 18 Pro'

xcrun simctl list devices available | grep -qF "    $name (" && exit 0

cd "$(dirname "$0")/../.." || exit 1
# A run cut short leaves a half-made simulator under the making name: start again from a new one. One still booted may be another
# run's, still making it, so it stays.
xcrun simctl list devices | sed -n "s/^    $making (\([0-9A-F-]*\)) (Shutdown).*/\1/p" | while read -r old; do xcrun simctl delete "$old"; done

udid=$(xcrun simctl create "$making" 'iPhone 18 Pro') || exit 1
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
  echo "PlusTests still fail on the new simulator, so it stays $making: see $log" >&2
  exit 1
fi
xcrun simctl shutdown "$udid"
xcrun simctl rename "$udid" "$name" || exit 1
echo "Made $name"
