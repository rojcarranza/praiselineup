#!/bin/sh
# Keeps a simulator's on-screen keyboard up: keep_keys_on_screen.sh <udid>
#
# A simulator that has rebooted raises no keys for a field in use, as if a hardware keyboard were connected, and tells the app the keyboard sits below the
# screen, where a test that a field clears it proves nothing. On a first boot the harness's typing can take the keys down and bring them back, and each
# return moves a page as no leader's typing would (task PREB-47). The scheme's test pre-action runs this for its destination. It stays set across reboots.
#
# It also marks the keyboard's slide-to-type tip as shown. A simulator that never showed it covers the keys with "Speed up your typing" the first
# time a test types, and shows the plain keys every time after, so a picture of a page with the keys up (the Join page in TeamToolsScreenshots)
# changed with the simulator's history.
set -e

udid=$1

xcrun simctl bootstatus "$udid" -b > /dev/null
xcrun simctl spawn "$udid" defaults write com.apple.keyboard.preferences AutomaticMinimizationEnabled -bool false
xcrun simctl spawn "$udid" defaults write com.apple.keyboard.preferences DidShowContinuousPathIntroduction -bool true
