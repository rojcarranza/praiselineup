#!/bin/sh
# Compares the screenshot harnesses' pictures with the approved ones in ios/ShotBaselines, or records new approved ones.
#
#   compare_screenshots.sh check  <udid>|--two [harness...]   fail when a picture no longer matches its approved one
#   compare_screenshots.sh record <udid>|--two [harness...]   write the approved pictures (only for a change meant to move the layout)
#
# Harnesses are ChartStateScreenshots, SundayStageScreenshots, TeamToolsScreenshots and EditorScreenshots, all four by default.
# Every steady state is taken at the default and the largest text size, in light and dark, one test for each of these four looks.
# <udid> takes all four looks one after the other on that simulator, which task_simulator.sh run makes with --stock: the approved
# pictures are of a simulator with every iOS service on, so one the script slimmed is refused.
# --two builds once and takes the light looks and the dark looks at the same time, on the task's two stock simulators through
# task_simulator.sh, so it is not run inside task_simulator.sh or infinitary-load-axi: it waits in both lines itself. The two halves
# run one after the other when one simulator place is free or another task waits for one.
# PL_SHOTS_ONLY=<name>,<name> narrows it to those states. PL_SHOTS_DIR=<folder> keeps the pictures that failed.
# Approved pictures are per device (iPhone 18 Pro, iPad Pro 11-inch); a device with none fails with "no approved picture".
set -u
usage="usage: compare_screenshots.sh check|record <udid>|--two [harness...]"
mode=${1:-}; udid=${2:-}
case "$mode" in check | record) ;; *) echo "$usage" >&2; exit 2 ;; esac
[ -n "$udid" ] || { echo "$usage" >&2; exit 2; }
shift 2
[ $# -gt 0 ] || set -- ChartStateScreenshots SundayStageScreenshots TeamToolsScreenshots EditorScreenshots

cd "$(dirname "$0")/../.." || exit 1
if [ "$udid" != --two ]; then
  name=$(xcrun simctl list devices | sed -n "s/^    \(.*\) ($udid) .*/\1/p")
  if printf '%s\n' "$name" | grep -E '^[A-Za-z0-9]+-[0-9a-f]{8} ' | grep -qvE ' stock( 2)?$'; then
    echo "refused: $name runs without some iOS services; give task_simulator.sh run --stock for the approved pictures" >&2
    exit 2
  fi
fi
# The -only-testing options for the looks named in $1, in every harness asked for.
only() {
  looks=$1
  shift
  for harness in "$@"; do
    for look in $looks; do printf ' -only-testing:PraiseLineupUITests/%s/test%s' "$harness" "$look"; done
  done
}
[ -n "${PL_SHOTS_ONLY:-}" ] && export TEST_RUNNER_PL_SHOTS_ONLY=$PL_SHOTS_ONLY
[ -n "${PL_SHOTS_DIR:-}" ] && export TEST_RUNNER_PL_SHOTS_DIR=$PL_SHOTS_DIR
export TEST_RUNNER_PL_SHOTS_BASELINES=$mode
sh ios/Tools/build_in_checkout.sh || exit 1

if [ "$udid" != --two ]; then
  # shellcheck disable=SC2046
  exec xcodebuild -project ios/PraiseLineup.xcodeproj -scheme PraiseLineup -destination "platform=iOS Simulator,id=$udid" \
    $(only "LightDefault DarkDefault LightLargest DarkLargest" "$@") test
fi

# Outside Infinitary there is no line to wait in.
line=""
command -v infinitary-load-axi > /dev/null 2>&1 && line=1

# Once, for both: a build in each run would make the two write one build folder at once. A generic destination has no active
# architecture, so without ARCHS it would build every one.
${line:+infinitary-load-axi run --processors 4 --memory-mib 6000 --} \
  xcodebuild -project ios/PraiseLineup.xcodeproj -scheme PraiseLineup -jobs 4 -destination "generic/platform=iOS Simulator" \
  ARCHS="$(uname -m)" build-for-testing || exit 1

logs=DerivedData/compare_screenshots
mkdir -p "$logs" || exit 1
# A stopped script stops both runs: a shell's background jobs ignore an interrupt, so it passes the stop to its process group.
trap 'trap "" HUP INT TERM; kill -TERM 0; wait; exit 130' HUP INT TERM

# $1 the log's name, $2 the task_simulator.sh option for its simulator, $3 its looks, then the harnesses.
half() {
  log=$logs/$1.log second=$2 looks=$3
  shift 3
  # shellcheck disable=SC2046,SC2086
  sh ios/Tools/task_simulator.sh run --stock $second ${line:+--processors 4 --memory-mib 4000} -- \
    xcodebuild -project ios/PraiseLineup.xcodeproj -scheme PraiseLineup -destination "platform=iOS Simulator,id={udid}" \
    -parallel-testing-enabled NO $(only "$looks" "$@") test-without-building > "$log" 2>&1
}
# A run's output, a wait for a simulator or for the Mac's line included, goes to its log alone, so name the logs before the wait.
echo "running both halves; each writes its progress and any wait in line to its own log: $PWD/$logs/light.log and $PWD/$logs/dark.log"
half light "" "LightDefault LightLargest" "$@" &
light=$!
half dark --second "DarkDefault DarkLargest" "$@" &
dark=$!

status=0
for run in "light:$light" "dark:$dark"; do
  name=${run%:*} code=0
  wait "${run#*:}" || code=$?
  echo "== the $name looks: exit $code, full log $logs/$name.log =="
  grep -E "error:|^Test [Cc]ase .*(passed|failed|skipped)|\*\* TEST|^running on|Executed [0-9]+ test" "$logs/$name.log"
  if [ "$code" -ne 0 ]; then
    status=$code
    tail -n 20 "$logs/$name.log"
  fi
done
exit "$status"
