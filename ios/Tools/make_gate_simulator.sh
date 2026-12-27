#!/bin/sh
# Makes the simulator the gate's unit test runs are copied from, `PL-gate iPhone 18 Pro`, when it is not there yet or is on another runtime than
# task_simulator.sh would pick: make_gate_simulator.sh
#
# gate_unit_tests.sh copies this simulator for each run and tests on the copy, so nothing runs on this one. A new simulator needs
# nothing readied first: PlusTests buy in StoreKit's test store with the test session's buyProduct, which asks no one to sign in.
set -u

name='PL-gate iPhone 18 Pro'
# The runtime is task_simulator.sh's pick, the lowest one at or above the app's own lowest iOS, not simctl's newest: the full run's
# stages clone this simulator too, so they run on what the tasks' simulators run on. Only its iPhone UI stage does not: that one
# compares the approved pictures and needs their iOS version (pictures_runtime.sh). Empty when the pick cannot be read, so a Mac that cannot say keeps simctl's choice and an existing simulator.
wanted=$(sh "$(dirname "$0")/task_simulator.sh" runtime --device 'iPhone 18 Pro' 2> /dev/null || true)
# Prints "<runtime> <udid>" for each simulator of the gate's name.
placed() {
  xcrun simctl list -j devices available 2> /dev/null | python3 -I -c '
import json, sys
try:
    devices = json.load(sys.stdin)["devices"]
except ValueError:
    sys.exit(0)
for runtime, found in devices.items():
    for device in found:
        if device["name"] == sys.argv[1]:
            print(runtime, device["udid"])
' "$name"
}
made() { xcrun simctl list devices available | grep -qF " $name ("; }
if made; then
  # One on another runtime is replaced; copies of it stay as they are, each run deletes its own.
  stale=$(placed | while read -r runtime old; do [ -n "$wanted" ] && [ "$runtime" != "$wanted" ] && echo "$old"; done)
  [ -n "$stale" ] || exit 0
  for old in $stale; do xcrun simctl shutdown "$old" 2> /dev/null; xcrun simctl delete "$old"; done
fi

# A run cut short leaves a half-made simulator behind, named with the process id of the run making it. Delete those whose run has gone;
# another run may still be making one.
xcrun simctl list devices | sed -n 's/^ *PL-gate making \([0-9]*\) iPhone 18 Pro (\([0-9A-F-]*\)).*/\1 \2/p' | while read -r pid old; do
  kill -0 "$pid" 2> /dev/null || { xcrun simctl shutdown "$old" 2> /dev/null; xcrun simctl delete "$old"; }
done

udid=$(xcrun simctl create "PL-gate making $$ iPhone 18 Pro" 'iPhone 18 Pro' ${wanted:+"$wanted"}) || exit 1
# Another run may have made one meanwhile; its copies are as good.
if made; then
  xcrun simctl delete "$udid"
  exit 0
fi
xcrun simctl rename "$udid" "$name" || exit 1
echo "Made $name"
