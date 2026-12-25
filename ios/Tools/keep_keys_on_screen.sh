#!/bin/sh
# Keeps a simulator's on-screen keyboard up: keep_keys_on_screen.sh <udid>
#
# A simulator that has rebooted raises no keys for a field in use, as if a hardware keyboard were connected, and tells the app the keyboard sits below the
# screen, where a test that a field clears it proves nothing. On a first boot the harness's typing can take the keys down and bring them back, and each
# return moves a page as no leader's typing would (task PREB-47). The scheme's test pre-action runs this for its destination. It stays set across reboots.
#
# It also marks the keyboard's slide-to-type tip as shown. A simulator that never showed it covers the keys with "Speed up your typing" the first
# time a test types, and shows the plain keys every time after, so a photograph of a page with the keys up (the Join page in TeamToolsScreenshots)
# changed with the simulator's history.
#
# As the harness attaches its hardware keyboard to type, iOS 27 turns automatic minimizing back on and takes the keys down, and now and then an animation of
# the keys never reports stopping, so XCTest waits 60 seconds before and after every later step of the test (issue #728). So it also sets plKeepKeysOnScreen
# in the simulator's global settings, and the app's debug build then keeps the keys up while the harness types (PraiseLineup/App/KeepKeysOnScreen.swift).
set -e

udid=$1

xcrun simctl bootstatus "$udid" -b > /dev/null
xcrun simctl spawn "$udid" defaults write com.apple.keyboard.preferences AutomaticMinimizationEnabled -bool false
xcrun simctl spawn "$udid" defaults write com.apple.keyboard.preferences DidShowContinuousPathIntroduction -bool true
xcrun simctl spawn "$udid" defaults write -g plKeepKeysOnScreen -bool true
