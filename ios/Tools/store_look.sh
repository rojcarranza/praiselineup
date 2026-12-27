#!/bin/sh
# Stores the light look in a shut-down simulator that has none stored: store_look.sh <udid>
#
# A simulator that starts with no stored look writes the first request for another one, such as a UI test's
# XCUIDevice.shared.appearance = .dark, and keeps showing the old look until it starts again. Call this before the boot.
set -e

folder="$HOME/Library/Developer/CoreSimulator/Devices/$1/data"
# A simulator simctl knows has this folder, so without it there is nothing to prepare, and the boot that follows says why.
[ -d "$folder" ] || exit 0
stored="$folder/Library/Preferences/com.apple.uikitservices.userInterfaceStyleMode.plist"
[ ! -e "$stored" ] || exit 0
mkdir -p "${stored%/*}"
# 1 is light, 2 dark.
plutil -create xml1 "$stored"
plutil -insert UserInterfaceStyleMode -integer 1 "$stored"
