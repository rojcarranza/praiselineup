#!/bin/sh
# Makes the simulator the gate's unit test runs are copied from, `JB-gate iPhone 18 Pro`, when it is not there yet: make_gate_simulator.sh
#
# gate_unit_tests.sh copies this simulator for each gate run and tests on the copy, so nothing runs on this one. A new simulator needs
# nothing readied first: PlusTests buy in StoreKit's test store with the test session's buyProduct, which asks no one to sign in.
set -u

name='JB-gate iPhone 18 Pro'
made() { xcrun simctl list devices available | grep -qF " $name ("; }
made && exit 0

# A run cut short leaves a half-made simulator behind, named with the process id of the run making it. Delete those whose run has gone;
# another run may still be making one.
xcrun simctl list devices | sed -n 's/^ *JB-gate making \([0-9]*\) iPhone 18 Pro (\([0-9A-F-]*\)).*/\1 \2/p' | while read -r pid old; do
  kill -0 "$pid" 2> /dev/null || { xcrun simctl shutdown "$old" 2> /dev/null; xcrun simctl delete "$old"; }
done

udid=$(xcrun simctl create "JB-gate making $$ iPhone 18 Pro" 'iPhone 18 Pro') || exit 1
# Another run may have made one meanwhile; its copies are as good.
if made; then
  xcrun simctl delete "$udid"
  exit 0
fi
xcrun simctl rename "$udid" "$name" || exit 1
echo "Made $name"
