#!/bin/sh
# Removes the app from the simulator with id $1, booting it when it is shut down and leaving it booted: task_simulator.sh run and the
# full run do this before their first launch, as removing the app is what ends the Live Activities an earlier run left (issue #1297).
# A simulator that has no such app is left as it is. The app's data goes with it, which no run relies on: each UI test starts on a
# data root of its own.
set -e
udid=$1
. "$(dirname "$0")/ios_project.sh"
xcrun simctl bootstatus "$udid" -b > /dev/null
xcrun simctl uninstall "$udid" "${bundle_id:?}"
