#!/bin/sh
# The nightly run: nightly_ui_tests.sh [--here | --ref <git ref>] [--only phones|ipad|journey]... [--no-post]
#
# Builds the app and its UI tests once, then runs, one after the other and each on its own clone of a simulator:
#   1. every UI suite on an iPhone 18 Pro,
#   2. every UI suite on an iPad Pro 11-inch,
#   3. the five phases of TwoDeviceJourney (A to E) on two iPhone clones, a leader's and a member's, against the test server.
# Nothing is retried: a test that fails once is a failure in the result, and the run never passes -retry-tests-on-failure.
# A skipped test is counted and shown, never counted as a pass; the journey phases count only when their one test passed.
#
# It tests origin/main in a checkout of its own (--ref picks another ref, --here the working copy this script is in), so the
# captain's work in progress is never in the run. The result goes to the run's folder (summary.md, the logs and the .xcresult
# bundles), to a macOS notification, and, when PE_NIGHTLY_ISSUE names a GitHub issue number in this repository, to a comment
# on that issue. Exit status is 0 only when every stage passed. ios/Tools/nightly_install.sh schedules it with launchd.
#
# Folders: PE_NIGHTLY_HOME (default ~/Library/Application Support/PlaySkillfully/nightly). Limit for one xcodebuild run in
# seconds: PE_NIGHTLY_STAGE_LIMIT (default 5400); PE_NIGHTLY_UI_SELECTION narrows the UI suites, as in -only-testing, to try the script. The tests' own accounts are named with this run's tag and phase E deletes them.
set -u

here=$(cd "$(dirname "$0")" && pwd)
repo=$(cd "$here/../.." && pwd)
home_dir=${PE_NIGHTLY_HOME:-$HOME/Library/Application Support/PlaySkillfully/nightly}
limit=${PE_NIGHTLY_STAGE_LIMIT:-5400}
ui_selection=${PE_NIGHTLY_UI_SELECTION:-PraiseEverywhereUITests}   # a narrower selection is for trying the script itself
mode=main
ref=origin/main
only=""
post=1
while [ $# -gt 0 ]; do
  case $1 in
    --here) mode=here; shift ;;
    --ref) mode=ref; ref=$2; shift 2 ;;
    --only) only="$only $2"; shift 2 ;;
    --no-post) post=0; shift ;;
    *) echo "usage: nightly_ui_tests.sh [--here | --ref <ref>] [--only phones|ipad|journey]... [--no-post]" >&2; exit 2 ;;
  esac
done
wanted() { [ -z "$only" ] || case " $only " in *" $1 "*) return 0 ;; *) return 1 ;; esac; }

export DEVELOPER_DIR=${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}
stamp=$(date +%Y-%m-%d-%H%M%S)
run="$home_dir/runs/$stamp"
mkdir -p "$run" || exit 1
rows="$run/stages.tsv"
: > "$rows"
log() { printf '%s %s\n' "$(date +%H:%M:%S)" "$*" | tee -a "$run/run.log" >&2; }

# One nightly run at a time; a lock whose run has gone is taken over.
lock="$home_dir/lock"
if ! mkdir "$lock" 2> /dev/null; then
  old=$(cat "$lock/pid" 2> /dev/null)
  if [ -n "$old" ] && kill -0 "$old" 2> /dev/null; then echo "a nightly run is already going (process $old)" >&2; exit 3; fi
  rm -rf "$lock"; mkdir "$lock" || exit 1
fi
echo $$ > "$lock/pid"

# Keep the Mac awake for the run, six hours at most (see gate_unit_tests.sh for why -s and -i).
( caffeinate -i -s -t 21600 -w $$ < /dev/null > /dev/null 2>&1 & )

sims="$run/simulators"     # ids of the clones this run made, one a line; clone_of runs in a subshell, so a file keeps them
: > "$sims"
work=""     # the checkout it made
cleanup() {
  [ -n "$limit_pid" ] && { pkill -P "$limit_pid" 2> /dev/null; kill "$limit_pid" 2> /dev/null; }
  finish
  for s in $(cat "$sims"); do xcrun simctl shutdown "$s" 2> /dev/null; xcrun simctl delete "$s" 2> /dev/null; done
  [ -n "$work" ] && git -C "$repo" worktree remove --force "$work" 2> /dev/null
  rm -rf "$lock"
}
limit_pid=
trap cleanup EXIT
# The whole run stops after PE_NIGHTLY_TOTAL_LIMIT seconds (default 4 hours), even when a simulator command hangs.
( sleep "${PE_NIGHTLY_TOTAL_LIMIT:-14400}"; printf '%s\tfailed\t0\t0\t0\tthe nightly run hit its total time limit and was stopped\n' "the run" >> "$rows"; kill $$ 2> /dev/null ) > /dev/null 2>&1 &
limit_pid=$!
trap 'exit 1' HUP INT TERM

# --- The source to test ---
if [ $mode = here ]; then
  src=$repo
else
  work="$home_dir/src-$stamp"
  git -C "$repo" fetch --quiet origin main || log "could not fetch origin; testing the last fetched $ref"
  git -C "$repo" worktree add --detach --quiet "$work" "$ref" || { log "no checkout of $ref"; exit 1; }
  src=$work
fi
commit=$(git -C "$src" rev-parse --short HEAD)
log "testing $commit ($mode)"
dd="$run/DerivedData"
proj="$src/ios/PraiseEverywhere.xcodeproj"

# --- Simulators: a base per device kept shut down, a clone per run ---
# A clone of a shut-down simulator starts from the base's clean state; nothing runs on a base.
# Prints the id of a new clone of the base called $1 (made from device type $2 when missing), named $3.
clone_of() {
  base=$(xcrun simctl list devices available | sed -n "s/^ *$1 (\([0-9A-F-]*\)).*/\1/p" | head -n 1)
  if [ -z "$base" ]; then
    base=$(xcrun simctl create "$1" "$2") || return 1
  fi
  xcrun simctl shutdown "$base" 2> /dev/null
  xcrun simctl clone "$base" "$3"
}
new_sim() { # $1 label, $2 base name, $3 device type
  id=$(clone_of "$2" "$3" "PE-nightly run $$ $1") || { log "no simulator for $1"; return 1; }
  echo "$id" >> "$sims"
  echo "$id"
}
# Clones a cut-short run left behind: delete those whose run has gone.
xcrun simctl list devices | sed -n 's/^ *PE-nightly run \([0-9]*\) .*(\([0-9A-F-]*\)) (.*/\1 \2/p' | while read -r pid old; do
  kill -0 "$pid" 2> /dev/null || { xcrun simctl shutdown "$old" 2> /dev/null; xcrun simctl delete "$old"; }
done
sh "$here/make_gate_simulator.sh" > /dev/null
phone_base='PE-gate iPhone 18 Pro'
ipad_base='PE-nightly base iPad Pro 11-inch'
ipad_type='iPad Pro 11-inch (M5)'

# --- Running one xcodebuild, stopped after $limit seconds; no retries ---
# stage <name> <xcresult name> <log name> <udid> <env assignments, space separated, or -> <xcodebuild test selection>...
status_of_last=0
xcb() { # $1 xcresult, $2 log, $3 udid, rest: extra xcodebuild arguments; TEST_RUNNER_* come from the environment
  result=$1 logfile=$2 udid=$3
  shift 3
  rm -rf "$result"
  xcodebuild -project "$proj" -scheme PraiseEverywhere -derivedDataPath "$dd" -destination "platform=iOS Simulator,id=$udid" \
    -resultBundlePath "$result" "$@" > "$logfile" 2>&1 &
  xpid=$!
  ( sleep "$limit"; echo "stopped after $limit seconds" >> "$logfile"; kill "$xpid" 2> /dev/null ) &
  wd=$!
  wait "$xpid"
  status_of_last=$?
  kill "$wd" 2> /dev/null
  wait "$wd" 2> /dev/null
  return 0
}
record() { # $1 name, $2 xcresult, $3 log, $4 expected passed count or 0
  python3 -I "$here/nightly_summary.py" row "$1" "$2" "$3" "$status_of_last" "$4" >> "$rows"
  tail -n 1 "$rows" | cut -f1,2 | tr '\t' ' ' | while read -r line; do log "$line"; done
}

# --- Build once ---
log "building"
xcb "$run/build.xcresult" "$run/build.log" "$(new_sim build "$phone_base" 'iPhone 18 Pro')" build-for-testing
if [ $status_of_last -ne 0 ]; then
  printf 'build\tfailed\t0\t0\t0\tthe app or its tests did not build; see build.log\n' >> "$rows"
else
  # --- The UI suites on an iPhone and an iPad ---
  if wanted phones; then
    log "UI suites on an iPhone 18 Pro"
    xcb "$run/ui-iphone.xcresult" "$run/ui-iphone.log" "$(new_sim iphone "$phone_base" 'iPhone 18 Pro')" test-without-building -only-testing:"$ui_selection"
    record "UI suites, iPhone 18 Pro" "$run/ui-iphone.xcresult" "$run/ui-iphone.log" 0
  fi
  if wanted ipad; then
    log "UI suites on an iPad Pro 11-inch"
    xcb "$run/ui-ipad.xcresult" "$run/ui-ipad.log" "$(new_sim ipad "$ipad_base" "$ipad_type")" test-without-building -only-testing:"$ui_selection"
    record "UI suites, iPad Pro 11-inch" "$run/ui-ipad.xcresult" "$run/ui-ipad.log" 0
  fi

  # --- The two-person journey: A leader, B member, D member (started first, waits), C leader, E cleanup ---
  if wanted journey; then
    jfile="$src/ios/PraiseEverywhereUITests/TwoDeviceJourney.swift"
    jdir="$run/journey"
    mkdir -p "$jdir/shots"
    tag="n$(date +%m%d%H%M)"
    leader=$(new_sim leader "$phone_base" 'iPhone 18 Pro')
    member=$(new_sim member "$phone_base" 'iPhone 18 Pro')
    for s in "$leader" "$member"; do xcrun simctl keychain "$s" reset 2> /dev/null; done
    export TEST_RUNNER_PE_JOURNEY_DIR="$jdir" TEST_RUNNER_PE_JOURNEY_RUN="$tag" TEST_RUNNER_PE_SHOTS_DIR="$jdir/shots"
    # Starts phase $1 on simulator $2 in the background or the foreground; the test name is read from the source.
    phase_args() {
      fn=$(sed -n "s/.*func \(testPhase$1[A-Za-z]*\)().*/\1/p" "$jfile" | head -n 1)
      echo "test-without-building -only-testing:PraiseEverywhereUITests/TwoDeviceJourney/$fn"
    }
    phase() { # $1 letter, $2 udid, $3 description
      log "journey phase $1"
      TEST_RUNNER_PE_JOURNEY_PHASE=$1 xcb "$jdir/$1.xcresult" "$jdir/$1.log" "$2" $(phase_args "$1")
      record "Two-person phase $1, $3" "$jdir/$1.xcresult" "$jdir/$1.log" 1
    }
    phase A "$leader" "the leader creates a church and publishes"
    last=$(tail -n 1 "$rows" | cut -f2)
    if [ "$last" = passed ]; then
      phase B "$member" "the member joins, marks ready and posts"
      last=$(tail -n 1 "$rows" | cut -f2)
    fi
    if [ "$last" = passed ]; then
      log "journey phase D (waits for C)"
      (
        TEST_RUNNER_PE_JOURNEY_PHASE=D xcb "$jdir/D.xcresult" "$jdir/D.log" "$member" $(phase_args D)
        echo $status_of_last > "$jdir/D.status"
      ) &
      dpid=$!
      n=0
      while [ ! -e "$jdir/member-waiting" ] && [ $n -lt 300 ] && kill -0 $dpid 2> /dev/null; do sleep 2; n=$((n + 1)); done
      phase C "$leader" "the leader sees the ready mark and posts"
      wait $dpid
      status_of_last=$(cat "$jdir/D.status" 2> /dev/null || echo 1)
      record "Two-person phase D, the member sees the push banner" "$jdir/D.xcresult" "$jdir/D.log" 1
    else
      printf 'Two-person phases C and D\tnot run\t0\t0\t0\tan earlier phase failed\n' >> "$rows"
    fi
    # E deletes the two test accounts even when an earlier phase failed.
    phase E "$leader" "the two test accounts are deleted"
  fi
fi

# --- The result ---
# Called at the end and, when the whole run is stopped (the total limit, a signal), from the exit trap, so a night always leaves a result.
finish() {
  [ -e "$run/summary.md" ] && return 0
  python3 -I "$here/nightly_summary.py" report "$rows" "$commit" "$stamp" "$run" > "$run/summary.md"
  ln -sfn "$run" "$home_dir/latest"
  overall=$(python3 -I "$here/nightly_summary.py" overall "$rows")
  log "result: $overall (summary: $run/summary.md)"
  if [ $post = 1 ]; then
    title="Play Skillfully nightly: $overall"
    osascript -e "display notification \"$(head -n 3 "$run/summary.md" | tail -n 1 | tr -d '"')\" with title \"$title\" subtitle \"$commit\"" 2> /dev/null || true
    if [ -n "${PE_NIGHTLY_ISSUE:-}" ]; then
      gh issue comment "$PE_NIGHTLY_ISSUE" --repo "$(git -C "$repo" remote get-url origin | sed 's#.*github.com[:/]##; s#\.git$##')" --body-file "$run/summary.md" > /dev/null 2>&1 \
        || log "could not comment on issue $PE_NIGHTLY_ISSUE"
    fi
  fi
}
finish
overall=$(python3 -I "$here/nightly_summary.py" overall "$rows")
[ "$overall" = passed ]
