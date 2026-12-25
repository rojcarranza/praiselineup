#!/bin/sh
# Compares the screenshot harnesses' pictures with the approved ones in ios/ShotBaselines, or records new approved ones.
#
#   compare_screenshots.sh check  <udid> [harness...]   fail when a picture no longer matches its approved one
#   compare_screenshots.sh record <udid> [harness...]   write the approved pictures (only for a change meant to move the layout)
#
# <udid> is a simulator of your own (task_simulator.sh up prints it); harnesses are ChartStateScreenshots, SundayStageScreenshots,
# TeamToolsScreenshots and EditorScreenshots, all four by default. Every steady state is taken at the default and the largest text
# size, in light and dark; PL_SHOTS_ONLY=<name>,<name> narrows it to those states. PL_SHOTS_DIR=<folder> keeps the pictures that failed.
# Approved pictures are per device (iPhone 18 Pro, iPad Pro 11-inch); a device with none fails with "no approved picture".
set -u
mode=${1:-}; udid=${2:-}
case "$mode" in check | record) ;; *) echo "usage: compare_screenshots.sh check|record <udid> [harness...]" >&2; exit 2 ;; esac
[ -n "$udid" ] || { echo "usage: compare_screenshots.sh check|record <udid> [harness...]" >&2; exit 2; }
shift 2
[ $# -gt 0 ] || set -- ChartStateScreenshots SundayStageScreenshots TeamToolsScreenshots EditorScreenshots

cd "$(dirname "$0")/../.." || exit 1
only=""
for harness in "$@"; do only="$only -only-testing:PraiseLineupUITests/$harness"; done
[ -n "${PL_SHOTS_ONLY:-}" ] && export TEST_RUNNER_PL_SHOTS_ONLY=$PL_SHOTS_ONLY
[ -n "${PL_SHOTS_DIR:-}" ] && export TEST_RUNNER_PL_SHOTS_DIR=$PL_SHOTS_DIR
export TEST_RUNNER_PL_SHOTS_BASELINES=$mode
sh ios/Tools/build_in_checkout.sh || exit 1
# shellcheck disable=SC2086
xcodebuild -project ios/PraiseLineup.xcodeproj -scheme PraiseLineup -destination "platform=iOS Simulator,id=$udid" $only test
