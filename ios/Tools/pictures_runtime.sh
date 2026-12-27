#!/bin/sh
# Prints the simulator runtime a checkout's approved pictures are for: pictures_runtime.sh <checkout>
#
# ios/ShotBaselines/ios-version names one iOS version, and ShotRun.swift compares no picture on another. The full run's iPhone UI stage
# makes its simulator on the runtime printed here (nightly_ui_tests.sh), whatever older ones the Mac also has.
# Exits 1, saying why, when that version is not installed or the Mac's runtimes cannot be read: the two need different
# steps, so one is never told as the other.
# Prints nothing for a checkout from before the file, whose pictures name no version.
set -u

here=$(cd "$(dirname "$0")" && pwd)
named="$1/ios/ShotBaselines/ios-version"
[ -e "$named" ] || exit 0
version=$(tr -d '[:space:]' < "$named")
if ! runtime=$(sh "$here/task_simulator.sh" runtime --device iphone --ios "$version"); then
  echo "The approved pictures are for iOS $version, and this Mac's simulator runtimes could not be read. Try again once 'xcrun simctl list runtimes' answers." >&2
  exit 1
fi
if [ -z "$runtime" ]; then
  echo "The approved pictures are for iOS $version (ios/ShotBaselines/ios-version), and this Mac has no simulator runtime of that version. Install it with: xcodebuild -downloadPlatform iOS -buildVersion $version" >&2
  exit 1
fi
echo "$runtime"
