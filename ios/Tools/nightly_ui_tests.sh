#!/bin/sh
# The full run: nightly_ui_tests.sh [--here | --ref <git ref>] [--only phones|ipad|live|journey|tsan|speed|archive|mac]... [--save-speed-baseline] [--no-post] [--again]
# The rerun:    nightly_ui_tests.sh --rerun <failed commit> --fix <commit on main> [--fix <commit>]... [--no-post]
#
# The rerun (nightly_rerun.py; docs/RELEASING.md, "Rerun what failed") builds the failed commit with only the test files and approved
# pictures the fixes change, runs every test the full run failed and every test in a changed test file, and, when all pass, writes
# `passed <commit> rerun <full run> <rerun>`. It refuses, before anything is built, whatever it cannot stand for.
#
# Run by hand, before a TestFlight upload, on the Mac the release is cut from; nothing schedules it.
#
# A full run of origin/main stops at once, writing nothing, when that commit already has a result file (passed or failed) in runs/*/result:
# the version was tested. --again runs it anyway (a hand-run option; --here, --ref and --only trials never skip).
#
# Builds the app and its UI tests once while it starts a local server, then runs, each on its own clone of a simulator, which the stage
# shuts down when it ends, so only the clones of the stages running are booted (two at most with the default PL_NIGHTLY_UI_WORKERS: the journey's, or the UI stages' when PL_NIGHTLY_UI_LANES=together):
#   1. the live sync tests (SyncLiveTests) on an iPhone clone,
#   2. the five phases of TwoDeviceJourney (A to E) on two iPhone clones, a leader's and a member's; the local server has no
#      APNs key, so once C has posted the announcement this script delivers the push C saved to the member's clone (xcrun simctl push),
#   3. the speed stage (PLS-125, item 13): PerformanceUITests measure launch time, peak memory in stage mode and stage opening on an
#      iPhone clone, and the three tab switches in a large church on the optimized Speed build (PLS-567), Library's first open and a letter of search at 2,000 and 5,000 songs (PLS-743), Add from library and Build a setlist with the Songbook on (PLS-1116), and a key typed into the song editor's title and chart on a long song (issue #1209), and ios/Tools/speed_baseline.py fails the stage when one is slower than ios/Tools/speed_baseline.json allows.
#      Each of its two clones measures only once its own processes are quiet after its first boot (ios/Tools/settle_simulator.py), and
#      once the Mac is free of other work, waiting up to PL_NIGHTLY_QUIET_WAIT seconds (900) for it (mac_quiet.py); a Mac
#      still busy then is measured anyway, and the stage's row says why it was busy.
#      --save-speed-baseline runs only this stage and writes that file from the result (commit it), after a change that moves a speed on
#      purpose. On the Mac that runs the full run record it from several runs under its ordinary load instead (ios/README.md, issue #740),
#   4. the release archive (PLS-813, part 3): ios/Tools/check_archive.py build writes the Google, Spotify and TelemetryDeck ids from Infisical into
#      the checkout (through the nightly's own Infisical login, infisical-identity in PL_NIGHTLY_HOME, when it is there; docs/SECRETS.md), makes an unsigned Release archive of it (CODE_SIGNING_ALLOWED=NO, no certificate) and checks it: the ids are not empty, the
#      live server address, the privacy manifest, the three extensions, Payments.releaseEnabled is false, and no test seed or stand-in (seedTwoGroups, FakeStorefront, ...) is in the binary or its dSYM.
#      It fails the run, so upload refuses a commit that would ship without them (0.2.1 and 0.2.2 shipped without the ids).
#      After it, on a Mac that holds the file mac-smoke-signing in PL_NIGHTLY_HOME, the Mac smoke check (ios/Tools/mac_smoke.py):
#      the app as a Mac runs it, every page and panel, failing on a crash no simulator shows. It signs with that Mac's development
#      certificate, so the file is its owner's yes to that; a Mac without it has no such row. --only mac runs it without the file.
#   5. the app's unit tests under the Thread Sanitizer (ios/Tools/tsan_unit_tests.sh), then, without it, the chart fit test that takes
#      only one song in five under it, on every song,
#   6. the server's tests under the Thread Sanitizer (the backend's scripts/test-tsan.sh, built in the kept folder PL_TEST_SCRATCH,
#      default ~/Library/Caches/PraiseLineup/server-tests), and
#   7. every UI suite on an iPhone 18 Pro and then, once that has ended, every UI suite on an iPad Pro 11-inch, each from its own copy of the build.
#      The iPhone's runs on the iOS version the approved pictures are for (ios/ShotBaselines/ios-version, pictures_runtime.sh), since it compares them. A Mac without that version ends the run with status 4 before anything is built, with no result.
#      Each stage is one simulator (PL_NIGHTLY_UI_WORKERS, default 1). The iPad's clone is booted and settled (settle_simulator.py) only
#      when its stage starts. PL_NIGHTLY_UI_LANES=together runs them at the same time instead, two simulators in use at once, with both
#      clones booted and settled one after the other before either stage starts its tests: four did not fit a 24 GB Mac (issue #716).
# The two UI stages take about 3 hours each on the December 2026 nights, so they go last: a slow run cuts them short, never the short stages,
# which before ran behind them and on 19 November 2026 never ran at all (issue #596).
# They ran side by side until PLS-1154: on a Mac still loaded from the Thread Sanitizer stages, single accessibility snapshots stalled
# 37 to 40 s and ended two iPad tests in "Timed out while evaluating UI query", though both passed alone.
# Stages 1, 2 and 7 run against a server of this run's own (ios/Tools/with_local_server.sh: the backend on a free local
# port, a throwaway database), never the shared test server; the UI suites' FirstRunUITests, LineupServerGroupUITests, OwnerAdminUITests
# and LicensedCatalogUITests take its address. When both UI stages run, the iPad's has a second server of its own (see use_ipad_server).
# Nothing is retried: a test that fails once is a failure in the result, and the run never passes -retry-tests-on-failure. The one
# exception is stage 5's sanitized run, which tsan_unit_tests.sh runs again whole after a crash of Xcode's sanitizer itself; the summary then says so.
# A skipped test is counted and shown, never counted as a pass; the journey phases count only when their one test passed.
#
# It tests origin/main in a checkout of its own (--ref picks another ref, --here the working copy this script is in), so the
# captain's work in progress is never in the run; the backend is tested from its own origin/main checkout the same way (PL_BACKEND_DIR is
# the backend clone to take it from, default ~/Dev/github.com/rojcarranza/praiselineup-backend, which a --here run tests as it is; with_local_server.sh stops when that clone is behind its origin/main unless PL_ALLOW_STALE_BACKEND=1). The result goes to the run's folder (summary.md, the logs and the .xcresult
# bundles), to a macOS notification, and to a comment on a GitHub issue of this repository: the one PL_NIGHTLY_ISSUE names (empty: none),
# or else, for a run that writes a result and for any rerun, issue 690; a comment that fails says why (post_summary). A run deletes its DerivedData folders and checkouts when it ends, and the next run what a killed one left; see "Holding the lock" and cleanup below for what the folders keep. Exit status is 0 only when every stage passed, or when the run skipped a version that already has a result.
#
# Folders: PL_NIGHTLY_HOME (default ~/Library/Application Support/PraiseLineup/nightly). Limit for one xcodebuild run in
# seconds: PL_NIGHTLY_STAGE_LIMIT (default 9000; ios/README.md says why), and for the whole run PL_NIGHTLY_TOTAL_LIMIT (default 32400, 9 hours: the UI stages take about 3 hours each in December 2026 and run one after the other, PLS-1154).
# A stage stops sooner when less time is left before the total limit, keeping PL_NIGHTLY_END_RESERVE seconds (default 600) for the
# summary and the cleanup, so a slow night still ends by itself with a row for every stage. The UI stages, which run last, stop only
# at that deadline. PL_NIGHTLY_UI_SELECTION narrows the UI suites, as in -only-testing, to try the script. The tests' own accounts
# are named with this run's tag and phase E deletes them.
set -u

here=$(cd "$(dirname "$0")" && pwd)
repo=$(cd "$here/../.." && pwd)
home_dir=${PL_NIGHTLY_HOME:-$HOME/Library/Application Support/PraiseLineup/nightly}
limit=${PL_NIGHTLY_STAGE_LIMIT:-9000}
total=${PL_NIGHTLY_TOTAL_LIMIT:-32400}
quiet_wait=${PL_NIGHTLY_QUIET_WAIT:-900}
mac=$(scutil --get LocalHostName 2> /dev/null || hostname -s)
ui_selection=${PL_NIGHTLY_UI_SELECTION:-PraiseLineupUITests}   # a narrower selection is for trying the script itself
# Simulators a UI stage uses at once: one for each device by default, so one in use at a time (two in all with PL_NIGHTLY_UI_LANES=together), which
# a 24 GB Mac holds (ios/README.md). With more, the suites that share the run's local server run in a second pass of their own.
ui_workers=${PL_NIGHTLY_UI_WORKERS:-1}
# How the iPhone and iPad UI stages share the night: one after the other by default (PLS-1154: run side by side on a loaded Mac, a
# single accessibility snapshot of the iPad's stalled 37 to 40 s and ended two tests in "Timed out while evaluating UI query"),
# or together, which PL_NIGHTLY_UI_LANES=together brings back.
ui_lanes=${PL_NIGHTLY_UI_LANES:-one-by-one}
case $ui_lanes in one-by-one|together) ;; *) echo "PL_NIGHTLY_UI_LANES must be one-by-one or together" >&2; exit 2 ;; esac
case $ui_workers in ''|*[!0-9]*|0) echo "PL_NIGHTLY_UI_WORKERS must be a whole number of 1 or more" >&2; exit 2 ;; esac
server_skips=""
[ "$ui_selection" = PraiseLineupUITests ] && [ "$ui_workers" -gt 1 ] && server_skips="-skip-testing:PraiseLineupUITests/FirstRunUITests -skip-testing:PraiseLineupUITests/LineupServerGroupUITests -skip-testing:PraiseLineupUITests/OwnerAdminUITests -skip-testing:PraiseLineupUITests/LicensedCatalogUITests"
# A full run tests origin/main with the scripts of this clone, so the clone follows main: before it, when this is a clean
# clone on main and no run holds the lock, it is fast-forwarded to origin/main, and when that changed the tools the script starts again
# from the new files. A trial (--here, --ref, --only) never moves it.
full=1
for a in "$@"; do case $a in --no-post|--again|--rerun|--fix) ;; --*) full="" ;; esac; done
if [ -n "$full" ] && [ -z "${PL_NIGHTLY_UPDATED:-}" ]; then
  if git -C "$repo" fetch --quiet origin main 2> /dev/null \
    && [ "$(git -C "$repo" symbolic-ref --short -q HEAD)" = main ] \
    && [ -z "$(git -C "$repo" status --porcelain 2> /dev/null)" ]; then
    holder=$(cat "$home_dir/lock/pid" 2> /dev/null)
    if ! { [ -n "$holder" ] && kill -0 "$holder" 2> /dev/null; }; then
      before=$(git -C "$repo" rev-parse HEAD)
      if git -C "$repo" merge --ff-only --quiet origin/main > /dev/null 2>&1 && ! git -C "$repo" diff --quiet "$before" HEAD -- ios/Tools; then
        PL_NIGHTLY_UPDATED=1 exec /bin/sh "$0" "$@"
      fi
    fi
  fi
fi
mode=main
ref=origin/main
only=""
post=1
save_baseline=
again=
rerun=
fixes=""
usage="usage: nightly_ui_tests.sh [--here | --ref <ref>] [--only phones|ipad|live|journey|tsan|speed|archive|mac]... [--save-speed-baseline] [--no-post] [--again], or --rerun <failed commit> --fix <commit on main>... [--no-post]"
while [ $# -gt 0 ]; do
  case $1 in
    --here) mode=here; shift ;;
    --ref) mode=ref; ref=$2; shift 2 ;;
    --only) only="$only $2"; shift 2 ;;
    --save-speed-baseline) save_baseline=1; only=" speed"; shift ;;
    --no-post) post=0; shift ;;
    --again) again=1; shift ;;
    --rerun) rerun=${2:?"$usage"}; shift 2 ;;
    --fix) fixes="$fixes ${2:?"$usage"}"; shift 2 ;;
    *) echo "$usage" >&2; exit 2 ;;
  esac
done
if [ -n "$rerun$fixes" ]; then
  [ -n "$rerun" ] && [ $mode = main ] && [ -z "$only$again" ] || { echo "$usage" >&2; exit 2; }
  mode=rerun
  # Its tests are the plan's, one worker at a time: the split for the local server suites is the whole bundle's.
  ui_workers=1 server_skips=""
fi
wanted() { [ -z "$only" ] || case " $only " in *" $1 "*) return 0 ;; *) return 1 ;; esac; }
# The speed tests a change runs by themselves count toward its limit (ui_minutes.py), which is asked before the build they need.
xcode=xcodebuild speed_xcode=xcodebuild
counted_speed() { python3 -I "$here/ui_minutes.py" run --device iphone -- xcodebuild "$@"; }
if [ $mode = here ] && [ -n "$only" ] && wanted speed; then
  speed_xcode=counted_speed
  python3 -I "$here/ui_minutes.py" check --device iphone -- xcodebuild -only-testing:PraiseLineupUITests/PerformanceUITests test-without-building || exit $?
fi

# A version that already has a result is not tested again, unless --again says so. This stops before the run's folder, lock or
# simulators exist, so a skipped run writes no result.
newest=""
if [ $mode = main ] && [ -z "$only" ]; then
  git -C "$repo" fetch --quiet origin main 2> /dev/null
  newest=$(git -C "$repo" rev-parse "$ref" 2> /dev/null)
  if [ -z "$again" ] && [ -n "$newest" ] && cat "$home_dir"/runs/*/result 2> /dev/null | grep -Eq " $newest( |\$)"; then
    echo "$ref ($newest) already has a nightly result; nothing to do (--again runs it anyway)" >&2
    exit 0
  fi
fi

export DEVELOPER_DIR=${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}
# One full run at a time; a lock whose run has gone is taken over.
lock="$home_dir/lock"
mkdir -p "$home_dir" || exit 1
if ! mkdir "$lock" 2> /dev/null; then
  old=$(cat "$lock/pid" 2> /dev/null)
  if [ -n "$old" ] && kill -0 "$old" 2> /dev/null; then echo "a nightly run is already going (process $old)" >&2; exit 3; fi
  rm -rf "$lock"; mkdir "$lock" || exit 1
fi
echo $$ > "$lock/pid"
# notify <title> <subtitle> <message>: a macOS notification. The words go to AppleScript as arguments, never inside its source, so a
# quote or backslash in gh-axi's error or in a folder name cannot break it.
notify() {
  osascript -e 'on run argv' -e 'display notification (item 3 of argv) with title (item 1 of argv) subtitle (item 2 of argv)' \
    -e 'end run' "$1" "$2" "$3" > /dev/null 2>&1 || true
}

# Keep the Mac awake while the run goes, at most that long (see gate_unit_tests.sh for why -s and -i).
( caffeinate -i -s -t "$total" -w $$ < /dev/null > /dev/null 2>&1 & )

# Holding the lock, no other run is using any run folder or checkout. A run keeps 2.5 to 3.6 GB of derived data, which its own exit deletes (cleanup
# below); a run that was killed without an exit leaves its derived data, so every earlier run's goes now, and a run older than
# PL_NIGHTLY_KEEP_DAYS days (14) keeps only its result, which release.py upload reads, and its summary.
for old in "$home_dir"/runs/*/; do
  [ -d "$old" ] && rm -rf "$old"DerivedData "$old"DerivedDataSpeed "$old"DerivedDataRelease "$old"DerivedDataArchive "$old"DerivedData-ipad "$old"mac-smoke/derived
done
cutoff=$(date -v-"${PL_NIGHTLY_KEEP_DAYS:-14}"d +%Y%m%d 2> /dev/null)
if [ -n "$cutoff" ]; then
  for old in "$home_dir"/runs/*/; do
    day=$(basename "$old" | cut -d- -f1-3 | tr -d -)
    case $day in ''|*[!0-9]*) continue ;; esac
    [ "$day" -lt "$cutoff" ] && find "$old" -mindepth 1 -maxdepth 1 ! -name result ! -name summary.md -exec rm -rf {} +
  done
fi
# A killed run also leaves its checkouts, a backend's 2.6 GB with its build (issue #1103), each still a worktree of the clone its own
# .git file names. --force twice removes one git left locked, as git worktree add keeps one until its checkout ends. rm -rf takes what
# git did not, such as a checkout its clone no longer lists, which git worktree remove leaves when a process still writes into the folder.
for old in "$home_dir"/src-* "$home_dir"/backend-*; do
  [ -d "$old" ] || continue
  common=$(git -C "$old" rev-parse --path-format=absolute --git-common-dir 2> /dev/null) \
    && git --git-dir="$common" worktree remove --force --force "$old" 2> /dev/null
  rm -rf "$old"
done

stamp=$(date +%Y-%m-%d-%H%M%S)
run="$home_dir/runs/$stamp"
mkdir -p "$run" || exit 1
rows="$run/stages.tsv"
first=
built=
pinned_backend=
if [ $mode = rerun ]; then
  git -C "$repo" fetch --quiet origin main || echo "could not fetch origin; the fix is looked for on the last fetched main" >&2
  # shellcheck disable=SC2086 # split on purpose: one word for each fix
  planned=$(python3 -I "$here/nightly_rerun.py" plan "$home_dir" "$repo" "$rerun" "$run" $fixes) || { status=$?; rm -rf "$run" "$lock"; exit "$status"; }
  planned_value() { printf '%s\n' "$planned" | sed -n "s/^$1=//p"; }
  first=$(planned_value first)
  built=$(planned_value built)
  pinned_backend=$(planned_value backend)
  rerun=$(planned_value commit)
  only=" $(python3 -I "$here/nightly_rerun.py" stages "$run/rerun.json")"
  # nightly_summary.py names both runs in the summary and the commit status with this.
  export PL_NIGHTLY_RERUN="rerun $stamp of full run $first"
fi
# rerun_ids <stage>: that stage's -only-testing arguments.
rerun_ids() { python3 -I "$here/nightly_rerun.py" select "$run/rerun.json" "$1"; }
# failures.tsv: stage, test id, message - one line a failing test, or `-` for the id of a failed stage that named none. The first mate
# starts one fix task per line the comment lists, so the file is written beside the rows (nightly_summary.py appends to it).
export PL_NIGHTLY_FAILURES="$run/failures.tsv"
: > "$rows"
log() { printf '%s %s\n' "$(date +%H:%M:%S)" "$*" | tee -a "$run/run.log" >&2; }

work=""
backend_work=""
backend_repo=${PL_BACKEND_DIR:-$HOME/Dev/github.com/rojcarranza/praiselineup-backend}
spid=""
ipad_spid=""   # the iPad UI stage's own server, when both UI stages run
server_url=""
side_pids=""   # the slow proxy and the share page's server, which live as long as the local server
# Stops the local servers, which drop their databases as they go, and the two small servers beside them.
# A server still building when its stage ended (or one that hangs on its way down) never sees its .stop file, and waiting for it held
# the run for as long as the build took. stop_one gives it PL_NIGHTLY_SERVER_STOP_SECONDS (default 120) and then ends it and what it started: its
# command first, so its trap, which waits for that command, runs and drops the database.
stop_one() {
  touch "$run/$2.stop"
  waited=0
  while kill -0 "$1" 2> /dev/null && [ $waited -lt "${PL_NIGHTLY_SERVER_STOP_SECONDS:-120}" ]; do sleep 1; waited=$((waited + 1)); done
  if kill -0 "$1" 2> /dev/null; then
    log "the $2 did not stop within $waited seconds; ending it"
    killtree "$1"
    grace=0
    while kill -0 "$1" 2> /dev/null && [ $grace -lt 20 ]; do sleep 1; grace=$((grace + 1)); done
    kill -9 "$1" 2> /dev/null
  fi
  wait "$1" 2> /dev/null
}
stop_server() {
  for p in $side_pids; do kill "$p" 2> /dev/null; wait "$p" 2> /dev/null; done
  side_pids=""
  [ -z "$ipad_spid" ] || { stop_one "$ipad_spid" ipad-server; ipad_spid=""; }
  [ -n "$spid" ] || return 0
  stop_one "$spid" server
  spid=""
}
sims="$run/simulators"     # ids of the clones this run made, one a line; clone_of runs in a subshell, so a file keeps them
: > "$sims"
# Comments the summary on the results issue. The fleet hears of a run only from that issue, so a comment that fails says why in the
# run log, in a notification and in not-posted: on 24 November 2026 a run could not find gh,
# and the missing comment left only a line without its reason in its error log.
# The comment goes through gh-axi, never plain gh (the project's rule). gh-axi prints its errors as `error:` and `code:` lines on
# stdout, not stderr, and exits 1 (2 for a flag it refuses), so both streams are read.
post_summary() {
  if command -v gh-axi > /dev/null 2>&1; then
    axi_out=$(gh-axi issue comment "$PL_NIGHTLY_ISSUE" --repo "$(git -C "$repo" remote get-url origin | sed 's#.*github.com[:/]##; s#\.git$##')" \
      --body-file "$run/summary.md" 2>&1)
    axi_status=$?
    [ $axi_status = 0 ] && { log "commented the summary on issue $PL_NIGHTLY_ISSUE"; return 0; }
    # gh-axi's error lines (what failed, often a code, sometimes what to try) as one line for the log, the notification and not-posted.
    not_posted=$(printf '%s\n' "$axi_out" | sed '/^[[:space:]]*$/d' | tr '\n' ' ' | sed 's/[[:space:]][[:space:]]*/ /g; s/ $//')
    [ -n "$not_posted" ] || not_posted="gh-axi exited with status $axi_status and said nothing"
  else
    not_posted="gh-axi is not on PATH ($PATH)"
  fi
  printf 'could not comment the summary on issue %s: %s\n' "$PL_NIGHTLY_ISSUE" "$not_posted" > "$run/not-posted"
  log "$(cat "$run/not-posted")"
  notify "PraiseLineup nightly: summary not posted" "issue $PL_NIGHTLY_ISSUE, $commit" "$not_posted"
}
# Puts the run's commit status (context nightly/full-run) on the tested commit, so the result is on GitHub beside the commit, not only in
# the issue. A refusal says why the way post_summary does, in the log, in not-posted and in a notification.
post_status() {
  slug=$(python3 -I "$here/nightly_summary.py" slug "$(git -C "$repo" config --get remote.origin.url)")
  if [ -z "$slug" ]; then log "no commit status: origin is not a GitHub address"; return 0; fi
  if ! command -v gh-axi > /dev/null 2>&1; then status_why="gh-axi is not on PATH ($PATH)"
  elif status_why=$(python3 -I "$here/nightly_summary.py" status "$rows" "$slug" "$full_commit" "https://github.com/$slug/issues/${PL_NIGHTLY_ISSUE:-690}"); then
    log "put the commit status nightly/full-run on $commit"; return 0
  fi
  printf 'could not put the commit status on %s: %s\n' "$commit" "$status_why" >> "$run/not-posted"
  log "could not put the commit status on $commit: $status_why"
  notify "PraiseLineup nightly: commit status not posted" "$commit" "$status_why"
}
# Tells the first mate of a failed run at once: a note in Infinitary's inbox (infinitary-axi note), which wakes the automation that starts one
# fix task for each failing test. The app hears of no new comment on a GitHub issue, so the comment alone reaches nobody in time. The request
# id is the commit, so a run repeated for it notes once. A Mac without the command, or with the inbox off, only logs it.
# The inbox takes a source or a request id only as one word of letters, digits and . _ : @ / + -, at most 128 (issue #1090).
note_inbox() {
  command -v infinitary-axi > /dev/null 2>&1 || { log "no inbox note: infinitary-axi is not on PATH ($PATH)"; return 0; }
  words=$(python3 -I "$here/nightly_summary.py" inbox-note "$PL_NIGHTLY_FAILURES" "$commit" "${PL_NIGHTLY_ISSUE:-690}" "$run")
  if note_out=$(infinitary-axi note --source praiselineup-nightly --request-id "nightly-failed-$full_commit" "$words" 2>&1); then
    log "noted the failed run in the Infinitary inbox: $note_out"
  else
    note_out=$(printf '%s' "$note_out" | tr '\n' ' ')
    printf 'could not note the failed run in the Infinitary inbox: %s\n' "$note_out" >> "$run/not-posted"
    log "could not note the failed run in the Infinitary inbox: $note_out"
    notify "PraiseLineup nightly: inbox note not sent" "$commit" "$note_out"
  fi
}
# The commits between this Mac's last passed run and this one, for the comment: where a new failure came in. Another Mac's runs are not
# read, so a later pass there can make the range longer than it needs to be. Empty when no passed run on this Mac is an ancestor of the
# tested commit (the first run, or a --ref trial of another line).
commit_range() {
  [ -n "$full_commit" ] || return 0
  last_passed=$(cat "$home_dir"/runs/*/result 2> /dev/null | awk '$1 == "passed" { c = $2 } END { print c }')
  if [ -z "$last_passed" ] || [ "$last_passed" = "$full_commit" ] || ! git -C "$src" merge-base --is-ancestor "$last_passed" "$full_commit" 2> /dev/null; then
    echo "No earlier passed run on this Mac covers a commit before this one, so there is no range to name."
    return 0
  fi
  echo "Commits since this Mac's last passed run: $(git -C "$src" rev-parse --short "$last_passed")..$commit ($(git -C "$src" rev-list --count "$last_passed..$full_commit") commits)"
  echo
  git -C "$src" log --oneline --max-count=20 "$last_passed..$full_commit" | sed 's/^/- /'
}
# Called at the end and, when the whole run is stopped (the total limit, a signal), from the exit trap, so a stopped run still leaves a result.
finish() {
  [ -e "$run/summary.md" ] && return 0
  python3 -I "$here/nightly_summary.py" failures "$rows" "$PL_NIGHTLY_FAILURES"
  range=""
  [ $mode = rerun ] || range=$(commit_range)
  python3 -I "$here/nightly_summary.py" report "$rows" "$commit" "$stamp" "$run" "$PL_NIGHTLY_FAILURES" "$range" "$mac" > "$run/summary.md"
  python3 -I "$here/ui_minutes.py" grown "$run" >> "$run/summary.md"
  # latest is the last full run of origin/main; a --here, --ref or --only trial leaves it where it was.
  [ $mode = main ] && [ -z "$only" ] && ln -sfn "$run" "$home_dir/latest"
  overall=$(python3 -I "$here/nightly_summary.py" overall "$rows")
  # result is what release.py upload reads: "passed <full commit>" or "failed <full commit>", for a full run of a checkout (main or --ref),
  # never a --here or --only trial or a narrowed UI selection, which test something other than a commit or only part of the run.
  # A rerun writes only a pass, which names both runs; a failed one leaves the full run's "failed" as the commit's result.
  if [ $mode = rerun ]; then
    [ "$overall" = passed ] && [ -e "$run/rerun-ended" ] && [ ! -e "$run/cut-short" ] && echo "passed $full_commit rerun $first $stamp" > "$run/result"
  elif [ $mode != here ] && [ -z "$only" ] && [ -n "$full_commit" ] && [ "$ui_selection" = PraiseLineupUITests ]; then
    echo "$overall $full_commit" > "$run/result"
  fi
  log "result: $overall (summary: $run/summary.md)"
  if [ $post = 1 ]; then
    notify "PraiseLineup nightly: $overall" "$commit" "$(head -n 3 "$run/summary.md" | tail -n 1)"
    # A run that upload can read, and a rerun whether it passed or not, reports on issue 690 unless told otherwise. A trial, or a
    # clone whose origin is not on GitHub, has no such default.
    if [ -z "${PL_NIGHTLY_ISSUE+set}" ] && { [ -e "$run/result" ] || [ $mode = rerun ]; } \
      && [ -n "$(python3 -I "$here/nightly_summary.py" slug "$(git -C "$repo" config --get remote.origin.url)")" ]; then
      PL_NIGHTLY_ISSUE=690
    fi
    [ -n "${PL_NIGHTLY_ISSUE:-}" ] && post_summary
    [ -e "$run/result" ] && post_status
    [ "$overall" = failed ] && [ -e "$run/result" ] && note_inbox
  fi
  return 0
}
cleanup() {
  # A signal from here on (the total limit firing late, a second Ctrl-C) no longer ends the run: the stop
  # trap's exit inside this exit trap would skip the rest and leave the clones, checkouts and lock behind (issue #180). The status stays.
  trap : HUP INT TERM
  [ -n "$limit_pid" ] && { pkill -P "$limit_pid" 2> /dev/null; kill "$limit_pid" 2> /dev/null; }
  # What a stop cut short still runs ends here, before the summary and before its simulator goes: the stage's watchdog, and phase D's
  # run in the background while C runs. Left alone they would run on after the script and, at the stage limit, write into a log and
  # signal an old pid (issue #182). The UI stages end the same way, each with its row.
  [ -n "$lanes" ] && lane_rows "the run ended while it ran"
  stop_child "$wd"
  stop_child "$dpid"
  [ -n "$refused" ] || finish
  for s in $(cat "$sims"); do xcrun simctl shutdown "$s" 2> /dev/null; xcrun simctl delete "$s" 2> /dev/null; done
  stop_server
  # The builds are not needed once the run has ended: the result bundles, logs and summary stay, the derived data goes (GBs a run).
  rm -rf "$run/DerivedData" "$run/DerivedDataSpeed" "$run/DerivedDataArchive" "$run/DerivedData-ipad"
  [ -n "$work" ] && git -C "$repo" worktree remove --force "$work" 2> /dev/null
  [ -n "$backend_work" ] && git -C "$backend_repo" worktree remove --force "$backend_work" 2> /dev/null
  rm -rf "$lock" ${refused:+"$run"}
}
# Stops a child of this script and everything it started, and waits for it. A process that ended on its own may have handed its pid
# to an unrelated one, so only a pid whose parent is this script is stopped.
stop_child() {
  [ -n "$1" ] && [ "$(ps -o ppid= -p "$1" 2> /dev/null | tr -d ' ')" = "$$" ] || return 0
  killtree "$1"
  wait "$1" 2> /dev/null
}
limit_pid=
wd=""      # the running stage's watchdog
dpid=""    # phase D's run, in the background while C runs
lanes=""   # the UI stages, started together though the iPad's waits for the iPhone's, "<pid>:<key>" each, in the order their rows go into stages.tsv
commit=unknown
full_commit=
refused=   # 1 when this Mac cannot run what was asked: the run leaves no folder, so no result says the commit was tested
trap cleanup EXIT
# The whole run stops after PL_NIGHTLY_TOTAL_LIMIT seconds (default 9 hours), even when a simulator command hangs. The timer acts
# only when its sleep ran out: cleanup stops that sleep first, and the timer's shell must then end without a row or a kill (issue #180).
( sleep "$total" || exit 0; printf '%s\tfailed\t0\t0\t0\tthe nightly run hit its total time limit and was stopped\n' "the run" >> "$rows"; kill $$ 2> /dev/null ) > /dev/null 2>&1 &
limit_pid=$!
# Every stage ends by this time, so the summary and the cleanup still fit inside the total limit (bounded below).
deadline=$(($(date +%s) + total - ${PL_NIGHTLY_END_RESERVE:-600}))
# A signal (timeout, Ctrl-C, the total limit's kill) ends the run: the stage it cut short becomes a failed row naming
# the signal, and that stage's xcodebuild is stopped with it, and cleanup its watchdog and phase D's run, so the summary says what
# happened and nothing runs on after the run.
running=""
xpid=""
stopped() { # $1 the signal's name
  if [ -n "$lanes" ]; then
    lane_rows "stopped by SIG$1 while it ran"
  elif [ -n "$running" ]; then
    [ -n "$xpid" ] && killtree "$xpid"
    printf '%s\tfailed\t0\t0\t0\tstopped by SIG%s while it ran; see %s\n' "$(basename "$running" .log)" "$1" "$(basename "$running")" >> "$rows"
  else
    printf 'the run\tfailed\t0\t0\t0\tstopped by SIG%s between stages\n' "$1" >> "$rows"
  fi
  exit 1
}
trap 'stopped HUP' HUP
trap 'stopped INT' INT
trap 'stopped TERM' TERM

# --- The source to test ---
if [ $mode = here ]; then
  src=$repo
else
  work="$home_dir/src-$stamp"
  [ $mode != rerun ] || ref=$built
  git -C "$repo" fetch --quiet origin main || log "could not fetch origin; testing the last fetched $ref"
  git -C "$repo" worktree add --detach --quiet "$work" "$ref" || { log "no checkout of $ref"; exit 1; }
  src=$work
fi
# Every picture test fails on another iOS version, so a Mac without the pictures' one hears it now, not hours into the run.
pictures=""
if wanted phones && ! pictures=$(sh "$here/pictures_runtime.sh" "$src"); then
  echo "Nothing was run. The iPhone UI stage compares the pictures; --only runs the other stages without it." >&2
  refused=1; exit 4
fi
if [ $mode = here ]; then
  backend_src=$backend_repo
elif [ -f "$backend_repo/Package.swift" ]; then
  backend_work="$home_dir/backend-$stamp"
  git -C "$backend_repo" fetch --quiet origin main || log "could not fetch the backend's origin"
  git -C "$backend_repo" worktree add --detach --quiet "$backend_work" "${pinned_backend:-origin/main}" || { log "no checkout of the backend's ${pinned_backend:-origin/main}"; backend_work=""; }
  backend_src=${backend_work:-$backend_repo}
else
  backend_src=$backend_repo
fi
# A rerun tests against the backend its full run did, or not at all.
[ $mode != rerun ] || [ -n "$backend_work" ] || { log "no checkout of the full run's backend $pinned_backend"; exit 1; }
git -C "$backend_src" rev-parse HEAD > "$run/backend" 2> /dev/null
export PL_BACKEND_DIR=$backend_src
if [ $mode = rerun ]; then
  # The checkout is the failed commit with the fixes' test files; the result, the status and the summary are the failed commit's.
  full_commit=$rerun
  commit=$(git -C "$src" rev-parse --short "$full_commit")
  log "rerun of full run $first on $commit, built as $built with the fixes$fixes; stages:$only"
else
  commit=$(git -C "$src" rev-parse --short HEAD)
  full_commit=$(git -C "$src" rev-parse HEAD)
  log "testing $commit ($mode)"
fi
dd="$run/DerivedData"
proj="$src/ios/PraiseLineup.xcodeproj"

# --- Simulators: a base per device kept shut down, a clone per run ---
# A clone of a shut-down simulator starts from the base's clean state; nothing runs on a base.
# Prints the id of a new clone of the base called $1 (made from device type $2 when missing, on runtime $4 or the newest), named $3.
clone_of() {
  base=$(xcrun simctl list devices available | sed -n "s/^ *$1 (\([0-9A-F-]*\)).*/\1/p" | head -n 1)
  [ -n "$base" ] || base=$(xcrun simctl create "$1" "$2" ${4:+"$4"}) || return 1
  xcrun simctl shutdown "$base" 2> /dev/null
  clone=$(xcrun simctl clone "$base" "$3") || return 1
  # The bases are never booted, so every clone needs its look stored before its first start.
  sh "$here/store_look.sh" "$clone" || return 1
  echo "$clone"
}
new_sim() { # $1 label, $2 base name, $3 device type, $4 the base's runtime or nothing
  id=$(clone_of "$2" "$3" "PL-nightly run $$ $1" "${4:-}") || { log "no simulator for $1"; return 1; }
  echo "$id" >> "$sims"
  echo "$id"
}
# Each stage shuts its clones down when it ends, and cleanup deletes them all. xcodebuild leaves the simulator it tested on booted, and
# a booted simulator holds gigabytes of the Mac's memory: with every clone left booted until cleanup, five were booted during the speed
# stage on a 24 GB Mac and its memory reached the warning level (issue #795).
shut_down() { for s; do [ -n "$s" ] && xcrun simctl shutdown "$s" 2> /dev/null; done; return 0; }
# Clones a cut-short run left behind: delete those whose run has gone.
xcrun simctl list devices | sed -n 's/^ *PL-nightly run \([0-9]*\) .*(\([0-9A-F-]*\)) (.*/\1 \2/p' | while read -r pid old; do
  kill -0 "$pid" 2> /dev/null || { xcrun simctl shutdown "$old" 2> /dev/null; xcrun simctl delete "$old"; }
done
sh "$here/make_gate_simulator.sh" > /dev/null
phone_base='PL-gate iPhone 18 Pro'
pictures_base=${pictures:+"PL-nightly base ${pictures##*.} iPhone 18 Pro"}   # one for each version, so new pictures never run on the old one's
ipad_base='PL-nightly base iPad Pro 11-inch'
ipad_type='iPad Pro 11-inch (M5)'

# --- Running one xcodebuild, stopped after $limit seconds; no retries ---
# stage <name> <xcresult name> <log name> <udid> <env assignments, space separated, or -> <xcodebuild test selection>...
status_of_last=0
# Stops a process and everything it started, children first so the shell above them can still run its own exit trap.
killtree() {
  for c in $(pgrep -P "$1" 2> /dev/null); do killtree "$c"; done
  kill "$1" 2> /dev/null
}
# bounded <log> <command...>: runs it with its output in the log, stopped after $limit seconds or at the run's deadline, whichever
# comes first, or at the deadline alone when $limit is empty; its status is in status_of_last. A stage the deadline leaves no time
# for does not start, and its log says why.
# killtree stops the watchdog's sleep before its shell, so the watchdog acts only when its sleep ran out, as the total limit's timer.
bounded() {
  logfile=$1
  shift
  stage_limit=$((deadline - $(date +%s)))
  why=", the time that was left before the run's total limit"
  [ -n "$limit" ] && [ $stage_limit -ge "$limit" ] && stage_limit=$limit why=""
  if [ $stage_limit -le 0 ]; then
    : > "$run/cut-short"
    echo "stopped after 0 seconds: no time was left before the run's total limit" > "$logfile"
    status_of_last=1
    return 0
  fi
  # The command appends to its log and the watchdog's line goes in once the command has ended, so that line is the log's last and
  # nothing overwrites it. Before, the command wrote from where it was in the file: on 19 November 2026 the stopped xcodebuild
  # wrote "** BUILD INTERRUPTED **" over "stopped after 9000 seconds", which left "ds".
  : > "$logfile"
  rm -f "$logfile.stopped"
  "$@" >> "$logfile" 2>&1 &
  xpid=$!
  running=$logfile
  ( sleep "$stage_limit" || exit 0; echo "stopped after $stage_limit seconds$why" > "$logfile.stopped"; killtree "$xpid" ) > /dev/null 2>&1 &
  wd=$!
  wait "$xpid"
  status_of_last=$?
  running="" xpid=""
  killtree "$wd"
  wait "$wd" 2> /dev/null
  wd=""
  if [ -e "$logfile.stopped" ]; then
    : > "$run/cut-short"
    cat "$logfile.stopped" >> "$logfile"
    rm -f "$logfile.stopped"
  fi
  return 0
}
xcb() { # $1 xcresult, $2 log, $3 udid, rest: extra xcodebuild arguments; TEST_RUNNER_* come from the environment
  result=$1 logfile=$2 udid=$3
  shift 3
  rm -rf "$result"
  # No UI test may hang longer (HUNG_SECONDS in ui_minutes.py): xcodebuild fails it and goes on with the next one.
  case " $*" in *" -only-testing:PraiseLineupUITests"*) set -- -test-timeouts-enabled YES -default-test-execution-time-allowance 600 "$@" ;; esac
  bounded "$logfile" "$xcode" -project "$proj" -scheme "${scheme:-PraiseLineup}" -derivedDataPath "$dd" -destination "platform=iOS Simulator,id=$udid" \
    -resultBundlePath "$result" "$@"
}
# Removes the app from a clone before the first launch on it: what an earlier run left of it, such as a stage mode Live Activity its
# base holds, can make iOS open the app in the place of a test's launch (issue #1297).
remove_app() { sh "$here/remove_app.sh" "$1" >> "$run/remove-app.log" 2>&1 || log "the app could not be removed from $1; see remove-app.log"; }
settled() { # $1 udid, $2 log name: boots the clone and waits until its own processes are quiet; the run's log gets the helper's last line
  remove_app "$1"
  bounded "$run/$2-settle.log" python3 -I "$here/settle_simulator.py" "$1"
  log "$(tail -n 1 "$run/$2-settle.log")"
}
# quiet <log name>: waits while other work keeps the Mac busy, up to $quiet_wait seconds, before a speed measurement; the run's own
# clones do not count. When the Mac is still busy, busy gets why, which the speed row opens with.
quiet() {
  bounded "$run/$1-quiet.log" python3 -I "$here/mac_quiet.py" --wait "$quiet_wait" --own "PL-nightly run $$ "
  found=$(tail -n 1 "$run/$1-quiet.log")
  log "$found"
  [ $status_of_last -eq 0 ] || busy="${busy:+$busy; }$1: $found"
}
record() { # $1 name, $2 xcresult, $3 log, $4 expected passed count or 0
  printf '%s\t%s\n' "$1" "$status_of_last" >> "$run/exits.tsv"
  python3 -I "$here/nightly_summary.py" row "$1" "$2" "$3" "$status_of_last" "$4" >> "$rows"
  tail -n 1 "$rows" | cut -f1,2 | tr '\t' ' ' | while read -r line; do log "$line"; done
}

record_script() { # $1 name, $2 log, $3 the result bundle when the script's xcodebuild wrote one: for a script that runs the tests itself
  printf '%s\t%s\n' "$1" "$status_of_last" >> "$run/exits.tsv"
  python3 -I "$here/nightly_summary.py" script "$1" "$2" "$status_of_last" ${3:+"$3"} >> "$rows"
  tail -n 1 "$rows" | cut -f1,2 | tr '\t' ' ' | while read -r line; do log "$line"; done
}

# --- The two UI stages, started in the background; by default the iPad's waits for the iPhone's to end ---
lane_name() { case $1 in iphone) echo "UI suites, iPhone 18 Pro" ;; *) echo "UI suites, iPad Pro 11-inch" ;; esac; }
# The two stages never share a server. One server has one owner account, licensed catalog, announcement list and set of switches,
# and each stage runs OwnerAdminUITests and LicensedCatalogUITests on them: on 4 and 5 December 2026 the iPad's OwnerAdminUITests
# deleted the owner's account while the iPhone's LicensedCatalogUITests was signed in to it, so both catalog tests failed.
# So when both run, the iPad's has a server of its own, and this points the run's server settings at it once the iPhone's has
# started. When it did not start, a failed row says so and the iPad's stage runs with none, so its server suites skip rather than
# reach the iPhone's server.
use_ipad_server() {
  server_url=$(address_of ipad-server "$ipad_spid")
  if [ -n "$server_url" ]; then
    log "the iPad UI stage's local server $server_url"
    export TEST_RUNNER_PL_SYNC_SERVER="$server_url" TEST_RUNNER_PL_FIRSTRUN_SERVER="$server_url" TEST_RUNNER_PL_JOURNEY_SERVER="$server_url"
  else
    unset TEST_RUNNER_PL_SYNC_SERVER TEST_RUNNER_PL_FIRSTRUN_SERVER TEST_RUNNER_PL_LINEUP_SERVER TEST_RUNNER_PL_JOURNEY_SERVER
    printf 'Local server of the iPad UI stage\tfailed\t0\t0\t0\tit did not start, so the first-run, lineup-server, owner admin and licensed catalog tests of the iPad UI stage did not run; see ipad-server.log\n' >> "$rows"
  fi
}
# Starts the UI suites on clone $2 from derived data $3, against the server at $server_url. The stage's row waits in lane-$1.tsv
# until both stages have ended, so stages.tsv keeps the iPhone's row before the iPad's whichever ends first.
# $4, when set, boots and settles the clone only after the stage with that pid has ended (0: none to wait for).
ui_lane() { # $1 iphone or ipad, $2 udid, $3 derived data, $4 pid to wait for
  rm -f "$run/lane-$1.started"
  [ -n "${4:-}" ] || log "$(lane_name "$1"): started"
  (
    # lane_rows stops a lane with a TERM when the run is stopped: its xcodebuild, its watchdog and its slow proxy end with it.
    proxy_pid=""
    trap '[ -n "$xpid" ] && killtree "$xpid"; [ -n "$wd" ] && killtree "$wd"; [ -n "$proxy_pid" ] && kill "$proxy_pid" 2> /dev/null; exit 1' HUP TERM
    # The nine slow-connection tests of LineupServerGroupUITests need slow_proxy.py in front of the server, with a rules file they write
    # their holds to. Each stage has its own, so a hold one stage's test sets never delays the other's requests; with no rule the proxy
    # forwards every request unchanged, so the suite's other tests run through it too.
    if [ -n "$server_url" ]; then
      proxy_port=$(free_port)
      : > "$run/slow-rules-$1.txt"
      python3 -I "$here/slow_proxy.py" "$proxy_port" "${server_url##*:}" "$run/slow-rules-$1.txt" "$run/slow-proxy-$1.log" > /dev/null 2>&1 &
      proxy_pid=$!
      export TEST_RUNNER_PL_LINEUP_SERVER="http://127.0.0.1:$proxy_port" TEST_RUNNER_PL_SLOW_RULES="$run/slow-rules-$1.txt"
    fi
    # The UI stages run last and nothing waits for them, so they have no stage limit of their own and stop only at the run's
    # deadline. On 20 November 2026 both were stopped at 9000 seconds, the iPhone's after 184 and the iPad's after 171 of 227
    # tests, and the run ended 3 hours 17 minutes after it started, with more than 2 hours 40 minutes of its 6 hours unused.
    rows="$run/lane-$1.tsv" dd=$3 limit=""
    # Its clone is booted and settled only now, so the Mac holds one UI clone at a time. A stop ends the wait within 2 seconds.
    if [ -n "${4:-}" ]; then
      while [ "$4" != 0 ] && kill -0 "$4" 2> /dev/null; do sleep 2; done
      settled "$2" "ui-$1"
      log "$(lane_name "$1"): started"
    fi
    : > "$run/lane-$1.started"
    # One worker, the default, runs every suite in one pass on the lane's own simulator. With more (PL_NIGHTLY_UI_WORKERS), two passes:
    # the first runs everything but the four suites that share this run's local server on that many simulators at once
    # (xcodebuild clones the lane's simulator for each further worker); the second runs those four one at a time on the lane's
    # own simulator, since they write to the one server. Only a whole-bundle selection has a second pass.
    parallel="-parallel-testing-enabled NO"
    [ "$ui_workers" -gt 1 ] && parallel="-parallel-testing-enabled YES -parallel-testing-worker-count $ui_workers"
    # The four screenshot harnesses are in this pass and skip unless asked: on the iPhone they compare each steady state with its
    # approved picture in ios/ShotBaselines. Nothing else ran the comparison, so 53 commits over 12 days left most pictures
    # failing unseen (PLS-1233). The iPad has no approved pictures, and the local server pass holds no harness.
    [ "$1" = iphone ] && export TEST_RUNNER_PL_SHOTS_BASELINES=check
    if [ $mode = rerun ]; then
      selected=$(rerun_ids "$1")
    else
      selected="-only-testing:$ui_selection -skip-testing:PraiseLineupUITests/PerformanceUITests $server_skips"
    fi
    # shellcheck disable=SC2086 # split on purpose: one word for each argument
    xcb "$run/ui-$1.xcresult" "$run/ui-$1.log" "$2" test-without-building $parallel $selected
    unset TEST_RUNNER_PL_SHOTS_BASELINES
    record "$(lane_name "$1")" "$run/ui-$1.xcresult" "$run/ui-$1.log" 0
    if [ -n "$server_skips" ]; then
      xcb "$run/ui-$1-server.xcresult" "$run/ui-$1-server.log" "$2" test-without-building -parallel-testing-enabled NO \
        -only-testing:PraiseLineupUITests/FirstRunUITests -only-testing:PraiseLineupUITests/LineupServerGroupUITests \
        -only-testing:PraiseLineupUITests/OwnerAdminUITests -only-testing:PraiseLineupUITests/LicensedCatalogUITests
      record "$(lane_name "$1"), local server suites" "$run/ui-$1-server.xcresult" "$run/ui-$1-server.log" 0
    fi
    [ -z "$proxy_pid" ] || kill "$proxy_pid" 2> /dev/null
    # Side by side, the other UI stage may run on for hours.
    shut_down "$2"
  ) &
  lanes="$lanes $!:$1"
}
# Ends the UI stages still running and puts each one's rows into stages.tsv in order: those of the passes it finished, then one
# for the pass it cut short that says what ended it ($1).
lane_rows() {
  for lane in $lanes; do
    lane_pid=${lane%%:*} key=${lane#*:}
    if [ "$(ps -o ppid= -p "$lane_pid" 2> /dev/null | tr -d ' ')" = "$$" ]; then
      kill "$lane_pid" 2> /dev/null
      wait "$lane_pid" 2> /dev/null
    fi
    lane_done=0
    if [ -s "$run/lane-$key.tsv" ]; then
      cat "$run/lane-$key.tsv" >> "$rows"
      lane_done=$(wc -l < "$run/lane-$key.tsv" | tr -d ' ')
    fi
    if [ "$lane_done" -eq 0 ]; then
      why="$1; see ui-$key.log"
      [ -e "$run/lane-$key.started" ] || why="stopped before it started, while the stage before it ran: $1; it wrote no ui-$key.log"
      printf '%s\tfailed\t0\t0\t0\t%s\n' "$(lane_name "$key")" "$why" >> "$rows"
    elif [ "$lane_done" -eq 1 ] && [ -n "$server_skips" ]; then
      printf '%s, local server suites\tfailed\t0\t0\t0\t%s; see ui-%s-server.log\n' "$(lane_name "$key")" "$1" "$key" >> "$rows"
    fi
  done
  lanes=""
}

# --- A server of this run's own, started while the app builds: with_local_server.sh holds it up until server.stop appears ---
# It builds the server from the backend's source first, which took 2 to 14 minutes on November 2026 nights.
# serve <name>: starts a server in the background, the script's log in $run/<name>.log, the server's own in $run/<name>-requests.log and
# its address in $run/<name>.url once it answers; with_local_server.sh holds it up until $run/<name>.stop appears. $! is its pid.
serve() {
  PL_SERVER_LOG="$run/$1-requests.log" sh "$here/with_local_server.sh" sh -c 'echo "$TEST_RUNNER_PL_SYNC_SERVER" > "$1"; while [ ! -e "$2" ]; do sleep 2; done' sh "$run/$1.url" "$run/$1.stop" \
    > "$run/$1.log" 2>&1 &
}
# address_of <name> <pid>: prints the server's address once it answers, or nothing when it ended first or after 15 minutes.
address_of() {
  n=0
  while [ ! -s "$run/$1.url" ] && [ $n -lt 450 ] && kill -0 "$2" 2> /dev/null; do sleep 2; n=$((n + 1)); done
  [ -s "$run/$1.url" ] && cat "$run/$1.url"
}
need_server=""
for st in phones ipad live journey; do wanted $st && need_server=1; done
if [ -n "$need_server" ]; then
  log "starting the local server"
  # OwnerAdminUITests and LicensedCatalogUITests need the server to treat this id as its owner (with_local_server.sh reads it).
  export TEST_RUNNER_PL_OWNER_ID="nightly-owner-$$-$(date +%s)"
  serve server
  spid=$!
fi

# --- Build once ---
log "building"
xcb "$run/build.xcresult" "$run/build.log" "$(new_sim build "$phone_base" 'iPhone 18 Pro')" build-for-testing
built=$status_of_last
if [ $built -ne 0 ]; then
  printf 'build\tfailed\t0\t0\t0\tthe app or its tests did not build; see build.log\n' >> "$rows"
  stop_server
elif [ -n "$spid" ]; then
  server_url=$(address_of server "$spid")
  if [ -n "$server_url" ]; then
    export TEST_RUNNER_PL_SYNC_SERVER="$server_url" TEST_RUNNER_PL_FIRSTRUN_SERVER="$server_url" TEST_RUNNER_PL_LINEUP_SERVER="$server_url" \
      TEST_RUNNER_PL_JOURNEY_SERVER="$server_url"
    log "local server $server_url"
    # The iPad UI stage's own server (use_ipad_server says why), started now that the first has built the backend, so it starts in seconds.
    if wanted phones && wanted ipad; then
      serve ipad-server
      ipad_spid=$!
    fi
    # slow_proxy.py for the slow-connection tests is started per UI stage (ui_lane), in front of that stage's server.
    free_port() { python3 -I -c 'import socket; s=socket.socket(); s.bind(("127.0.0.1",0)); print(s.getsockname()[1])'; }
    # ShareFromSafariUITests shares the saved chord page, which a web server of this run serves (as with_share_page.sh does).
    share_port=$(free_port)
    python3 -I -m http.server "$share_port" --bind 127.0.0.1 --directory "${work:-$repo}/ios/PraiseLineupTests/Fixtures" > /dev/null 2>&1 &
    side_pids="$side_pids $!"
    export TEST_RUNNER_PL_SHARE_PAGE_URL="http://127.0.0.1:$share_port/chord-page-amazing-grace.html"
  else
    server_url=""
    printf 'Local server\tfailed\t0\t0\t0\tit did not start, so the live sync, first-run, lineup-server and two-person tests did not run; see server.log\n' >> "$rows"
    stop_server
  fi
fi

# The stages that take minutes go first, so a slow night cuts the long UI stages at the end short rather than these.
if [ $built -eq 0 ]; then
  # --- The live sync tests: a leader and a member through the real sync engine against the local server ---
  if wanted live; then
    if [ -n "$server_url" ]; then
      log "live sync tests on an iPhone 18 Pro"
      live_sim=$(new_sim live "$phone_base" 'iPhone 18 Pro')
      remove_app "$live_sim"
      selected=-only-testing:PraiseLineupTests/SyncLiveTests
      [ $mode != rerun ] || selected=$(rerun_ids live)
      # shellcheck disable=SC2086 # split on purpose: one word for each argument
      xcb "$run/live-sync.xcresult" "$run/live-sync.log" "$live_sim" test-without-building $selected
      record "Live sync tests, iPhone 18 Pro" "$run/live-sync.xcresult" "$run/live-sync.log" -1
      shut_down "$live_sim"
    else
      printf 'Live sync tests, iPhone 18 Pro\tnot run\t0\t0\t0\tno local server\n' >> "$rows"
    fi
  fi

  # --- The two-person journey: A leader, B member, D member (started first, waits), C leader, E cleanup ---
  if wanted journey && [ -z "$server_url" ]; then
    printf 'Two-person phases A to E\tnot run\t0\t0\t0\tno local server\n' >> "$rows"
  elif wanted journey; then
    jfile="$src/ios/PraiseLineupUITests/TwoDeviceJourney.swift"
    jdir="$run/journey"
    mkdir -p "$jdir/shots"
    tag="n$(date +%m%d%H%M)"
    leader=$(new_sim leader "$phone_base" 'iPhone 18 Pro')
    member=$(new_sim member "$phone_base" 'iPhone 18 Pro')
    export TEST_RUNNER_PL_JOURNEY_DIR="$jdir" TEST_RUNNER_PL_JOURNEY_RUN="$tag" TEST_RUNNER_PL_SHOTS_DIR="$jdir/shots"
    # Starts phase $1 on simulator $2 in the background or the foreground; the test name is read from the source.
    phase_args() {
      fn=$(sed -n "s/.*func \(testPhase$1[A-Za-z]*\)().*/\1/p" "$jfile" | head -n 1)
      echo "test-without-building -only-testing:PraiseLineupUITests/TwoDeviceJourney/$fn"
    }
    phase() { # $1 letter, $2 udid, $3 description
      log "journey phase $1"
      TEST_RUNNER_PL_JOURNEY_PHASE=$1 xcb "$jdir/$1.xcresult" "$jdir/$1.log" "$2" $(phase_args "$1")
      record "Two-person phase $1, $3" "$jdir/$1.xcresult" "$jdir/$1.log" 1
    }
    remove_app "$leader"
    phase A "$leader" "the leader creates a church and publishes"
    last=$(tail -n 1 "$rows" | cut -f2)
    if [ "$last" = passed ]; then
      remove_app "$member"
      phase B "$member" "the member joins, marks ready and posts"
      last=$(tail -n 1 "$rows" | cut -f2)
    fi
    if [ "$last" = passed ]; then
      log "journey phase D (waits for C)"
      (
        TEST_RUNNER_PL_JOURNEY_PHASE=D xcb "$jdir/D.xcresult" "$jdir/D.log" "$member" $(phase_args D)
        echo $status_of_last > "$jdir/D.status"
      ) &
      dpid=$!
      n=0
      while [ ! -e "$jdir/member-waiting" ] && [ $n -lt 300 ] && kill -0 $dpid 2> /dev/null; do sleep 2; n=$((n + 1)); done
      phase C "$leader" "the leader sees the ready mark and posts"
      # The local server has no APNs key and sends no push. C saved the push the server would send the member for the
      # announcement; delivered to the member's clone, the open app shows its banner and fetches the feed, as D expects.
      if [ -e "$jdir/leader-posted" ]; then
        app_id=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$dd/Build/Products/Debug-iphonesimulator/PraiseLineup.app/Info.plist")
        log "journey push of the announcement to the member"
        xcrun simctl push "$member" "$app_id" "$jdir/announcement-push.json" > "$jdir/push.log" 2>&1 \
          || log "the announcement's push did not reach the member's simulator; see journey/push.log"
      fi
      wait $dpid
      dpid=""
      status_of_last=$(cat "$jdir/D.status" 2> /dev/null || echo 1)
      record "Two-person phase D, the member sees the push banner" "$jdir/D.xcresult" "$jdir/D.log" 1
    else
      printf 'Two-person phases C and D\tnot run\t0\t0\t0\tan earlier phase failed\n' >> "$rows"
    fi
    # E runs on the leader's clone alone.
    shut_down "$member"
    # E deletes the two test accounts even when an earlier phase failed.
    phase E "$leader" "the two test accounts are deleted"
    shut_down "$leader"
    # The stages after the journey must not run with its settings: PL_SHOTS_DIR would turn on every screenshot harness
    # and per-test picture, and a phase would run instead of skipping. sh keeps an assignment that prefixes a function
    # call, such as the phase's in phase(), exported after the call, so it is unset here too.
    unset TEST_RUNNER_PL_JOURNEY_PHASE TEST_RUNNER_PL_JOURNEY_DIR TEST_RUNNER_PL_JOURNEY_RUN TEST_RUNNER_PL_SHOTS_DIR
  fi

  # --- Speed: launch, memory and stage opening in the Debug build, the tab switches in the Speed build, against the saved baseline, on iPhone clones of their own ---
  # A tab switch is measured on an optimized build because a Debug one is several times slower than the app a person holds (PLS-567); the other
  # three keep the Debug build their saved medians came from. The optimized build is the Speed configuration: Release's settings plus the
  # compile condition PL_SPEED, which keeps the two-group and large-church seeds these tests launch with; the archive (Release) never sets it, so
  # no seed reaches the App Store build (check_archive.py). The unit tests import the app with @testable and cannot build against an optimized app,
  # so it uses the scheme PraiseLineupSpeed, which holds the UI tests alone.
  # Each clone is booted and left until its own processes are quiet before anything is measured on it (settle_simulator.py): a clone
  # of a never-booted base spends its first minutes indexing its system apps, and on 27 November 2026 the first Library test measured
  # inside that time took twice as long as on a settled clone and failed the stage. Then the Mac itself has to be free (quiet above):
  # on 6 December 2026 a run on request measured while other tasks' builds and tests loaded the Mac, every tab switch took twice its
  # usual time and Library's first open failed at 0.587 and 0.641 s, where main read 0.229 s on the idle Mac.
  if wanted speed; then
    log "speed on an iPhone 18 Pro"
    busy=""
    sim_speed=$(new_sim speed "$phone_base" 'iPhone 18 Pro')
    settled "$sim_speed" speed
    quiet speed
    xcode=$speed_xcode
    xcb "$run/speed.xcresult" "$run/speed.log" "$sim_speed" test-without-building -only-testing:PraiseLineupUITests/PerformanceUITests \
      -skip-testing:PraiseLineupUITests/PerformanceUITests/testTabSwitches -skip-testing:PraiseLineupUITests/PerformanceUITests/testLibraryAt2000Songs \
      -skip-testing:PraiseLineupUITests/PerformanceUITests/testLibraryAt5000Songs \
      -skip-testing:PraiseLineupUITests/PerformanceUITests/testAddFromLibrary -skip-testing:PraiseLineupUITests/PerformanceUITests/testBuildASetlist \
      -skip-testing:PraiseLineupUITests/PerformanceUITests/testSongEditorChartTyping -skip-testing:PraiseLineupUITests/PerformanceUITests/testSongEditorTitleTyping
    speed_status=$status_of_last
    shut_down "$sim_speed"
    log "tab switches on an iPhone 18 Pro, Speed build"
    debug_dd=$dd
    dd="$run/DerivedDataSpeed"
    scheme=PraiseLineupSpeed
    sim_tabs=$(new_sim speedtabs "$phone_base" 'iPhone 18 Pro')
    xcb "$run/speed-tabs-build.xcresult" "$run/speed-tabs-build.log" "$sim_tabs" -configuration Speed build-for-testing
    if [ $status_of_last -eq 0 ]; then
      settled "$sim_tabs" speed-tabs
      quiet speed-tabs
      xcb "$run/speed-tabs.xcresult" "$run/speed-tabs.log" "$sim_tabs" -configuration Speed test-without-building -only-testing:PraiseLineupUITests/PerformanceUITests/testTabSwitches \
        -only-testing:PraiseLineupUITests/PerformanceUITests/testLibraryAt2000Songs -only-testing:PraiseLineupUITests/PerformanceUITests/testLibraryAt5000Songs \
        -only-testing:PraiseLineupUITests/PerformanceUITests/testAddFromLibrary -only-testing:PraiseLineupUITests/PerformanceUITests/testBuildASetlist \
        -only-testing:PraiseLineupUITests/PerformanceUITests/testSongEditorChartTyping -only-testing:PraiseLineupUITests/PerformanceUITests/testSongEditorTitleTyping
    fi
    tabs_status=$status_of_last
    shut_down "$sim_tabs"
    dd=$debug_dd xcode=xcodebuild
    scheme=PraiseLineup
    if [ $speed_status -ne 0 ]; then status_of_last=$speed_status; else status_of_last=$tabs_status; fi
    speed_results="$run/speed.xcresult,$run/speed-tabs.xcresult"
    if [ -n "$save_baseline" ]; then
      if [ $status_of_last -eq 0 ] && python3 -I "$here/speed_baseline.py" save "$speed_results" "$repo/ios/Tools/speed_baseline.json"; then
        log "saved ios/Tools/speed_baseline.json in $repo; commit it"
        printf 'Speed baseline saved\tpassed\t1\t0\t0\t\n' >> "$rows"
      else
        printf 'Speed baseline saved\tfailed\t0\t1\t0\tthe speed tests did not finish or measured nothing; see speed.log and speed-tabs.log\n' >> "$rows"
      fi
    else
      python3 -I "$here/speed_baseline.py" check "$speed_results" "$src/ios/Tools/speed_baseline.json" "$status_of_last" "$busy" \
        "$run/speed.log" "$run/speed-tabs.log" >> "$rows"
      tail -n 1 "$rows" | cut -f1,2 | tr '\t' ' ' | while read -r line; do log "$line"; done
    fi
  fi
fi

# --- The release archive: what release.py upload would build, unsigned, and what it must hold ---
if wanted archive; then
  log "unsigned Release archive"
  bounded "$run/archive.log" python3 -I "$here/check_archive.py" build "$src" "$run/Release.xcarchive" "$run/DerivedDataArchive"
  python3 -I "$here/nightly_summary.py" archive "Release archive, unsigned" "$run/archive.log" "$status_of_last" >> "$rows"
  tail -n 1 "$rows" | cut -f1,2 | tr '\t' ' ' | while read -r line; do log "$line"; done
  rm -rf "$run/DerivedDataArchive" "$run/Release.xcarchive"
fi

# --- The Mac smoke check: the iPad app on this Mac, every page and panel ---
# Only ui_lane's own subshell changes rows.
# shellcheck disable=SC2031
if wanted mac; then
  if [ -z "$only" ] && [ ! -f "$home_dir/mac-smoke-signing" ]; then
    log "Mac smoke check left out: no mac-smoke-signing file in $home_dir"
  else
    log "Mac smoke check"
    bounded "$run/mac-smoke.log" python3 -I "$src/ios/Tools/mac_smoke.py" --out "$run/mac-smoke"
    python3 -I "$here/nightly_summary.py" archive "Mac smoke check" "$run/mac-smoke.log" "$status_of_last" >> "$rows"
    tail -n 1 "$rows" | cut -f1,2 | tr '\t' ' ' | while read -r line; do log "$line"; done
    rm -rf "$run/mac-smoke/derived"
    # A passed run's pictures are some 500 MB that nothing reads; a failed run's show what was on screen.
    [ "$status_of_last" -ne 0 ] || rm -f "$run/mac-smoke"/*.png
  fi
fi

# --- The Thread Sanitizer runs, the app's unit tests and then the server's, with the chart fit on every song between them ---
if wanted tsan; then
  log "app unit tests under the Thread Sanitizer"
  # The counts come from the result bundle: the log's own totals leave out every test of a test process a race report ended.
  selected=""
  [ $mode != rerun ] || selected=$(rerun_ids tsan)
  # shellcheck disable=SC2086 # split on purpose: one word for each argument
  bounded "$run/tsan-app.log" sh "$src/ios/Tools/tsan_unit_tests.sh" -resultBundlePath "$run/tsan-app.xcresult" $selected
  record_script "App unit tests, Thread Sanitizer" "$run/tsan-app.log" "$run/tsan-app.xcresult"
  # Under the sanitizer ChartFitTests' fit on every measured screen takes a sample of the songs, so it runs once more here, on every
  # song, from the run's own build.
  chart_row="Chart fit on every song, no sanitizer"
  if [ $mode = rerun ] && [ -z "$(rerun_ids chart)" ]; then
    :   # neither failed nor changed
  elif [ $built -eq 0 ]; then
    log "chart fit on every song"
    chart_sim=$(new_sim chartfit "$phone_base" 'iPhone 18 Pro')
    remove_app "$chart_sim"
    export TEST_RUNNER_PL_SLOW_TESTS=all
    xcb "$run/chart-fit.xcresult" "$run/chart-fit.log" "$chart_sim" test-without-building \
      -only-testing:PraiseLineupTests/ChartFitTests/testAutoNeverNeedsMorePagesThanOneColumnAndNeverBreaksAWordOnEveryMeasuredScreen
    unset TEST_RUNNER_PL_SLOW_TESTS
    # Exactly one passed and none skipped: a renamed or skipped test must not pass the stage.
    record "$chart_row" "$run/chart-fit.xcresult" "$run/chart-fit.log" 1
    shut_down "$chart_sim"
  else
    printf '%s\tnot run\t0\t0\t0\tthe app or its tests did not build\n' "$chart_row" >> "$rows"
  fi
  if [ $mode = rerun ]; then
    :   # no fix changes the server
  elif [ -f "$backend_src/scripts/test-tsan.sh" ]; then
    log "server tests under the Thread Sanitizer"
    # The run's backend checkout is new each run and its own .build empty, so a build there fetched every package from GitHub again.
    # PL_TEST_SCRATCH (the backend's scripts/run-tests.sh, which builds in its tsan/ subfolder) keeps the build in a folder that outlives
    # the checkout, so with an unchanged Package.resolved nothing is fetched. The folder sits beside with_local_server.sh's server-build,
    # not inside it, since that one is a SwiftPM build folder of its own.
    bounded "$run/tsan-server.log" env PL_TEST_SCRATCH="${PL_TEST_SCRATCH:-$HOME/Library/Caches/PraiseLineup/server-tests}" \
      sh "$backend_src/scripts/test-tsan.sh"
    record_script "Server tests, Thread Sanitizer" "$run/tsan-server.log"
  else
    printf 'Server tests, Thread Sanitizer\tfailed\t0\t0\t0\tno scripts/test-tsan.sh in %s\n' "$backend_src" >> "$rows"
  fi
fi

# --- The UI suites on an iPhone and then an iPad (side by side with PL_NIGHTLY_UI_LANES=together) ---
# The two xcodebuild runs each take derived data of their own, so they could run at once: the iPad's is a copy of the build's, an APFS clone where it can be.
if [ $built -eq 0 ] && { wanted phones || wanted ipad; }; then
  wanted phones && phone_sim=$(new_sim iphone "${pictures_base:-$phone_base}" 'iPhone 18 Pro' "$pictures")
  if wanted ipad; then
    ipad_sim=$(new_sim ipad "$ipad_base" "$ipad_type")
    cp -c -R "$dd" "$run/DerivedData-ipad" 2> /dev/null || { rm -rf "$run/DerivedData-ipad"; cp -R "$dd" "$run/DerivedData-ipad"; }
  fi
  # Side by side (PL_NIGHTLY_UI_LANES=together), both clones are booted and settled, one after the other, before either stage starts its
  # tests; one by one, the iPad's clone is booted and settled by its own stage once the iPhone's has ended. A test runner's first start loads
  # Accessibility on its main thread, and XCTest aborts the runner when that takes past 70 s. On 6 December 2026 xcodebuild booted
  # the two never-booted clones at once and started the iPad's runner 3 minutes later, while both still did their first-boot work:
  # its main thread loaded Accessibility for over 70 s and the runner crashed before its first test (handleStalledWait), failing
  # every iPad suite. One after the other, neither clone's first boot shares the Mac with the other's.
  wanted phones && settled "$phone_sim" ui-iphone
  [ "$ui_lanes" = together ] && wanted ipad && settled "$ipad_sim" ui-ipad
  wanted phones && ui_lane iphone "$phone_sim" "$dd"
  if [ -n "$ipad_spid" ]; then
    use_ipad_server
  fi
  if [ "$ui_lanes" = together ]; then
    wanted ipad && ui_lane ipad "$ipad_sim" "$run/DerivedData-ipad"
  else
    # The iPad's stage is started now, with its own server's settings, and waits for the iPhone's to end (the iPhone lane's pid, or 0 when it is not run).
    first_lane=${lanes# }
    first_pid=${first_lane%%:*}
    wanted ipad && ui_lane ipad "$ipad_sim" "$run/DerivedData-ipad" "${first_pid:-0}"
  fi
  for lane in $lanes; do wait "${lane%%:*}"; done
  lane_rows "it ended without a result"
fi
stop_server
# Only ui_lane's own subshell changes rows.
# shellcheck disable=SC2031
if [ $mode = rerun ]; then
  # Only the judge's own row lets the rerun pass: a judge that crashed has checked nothing.
  if judged=$(python3 -I "$here/nightly_rerun.py" judge "$run/rerun.json" "$run" 2>> "$run/run.log") && [ -n "$judged" ]; then
    printf '%s\n' "$judged" >> "$rows"
    : > "$run/rerun-ended"
  else
    printf 'Rerun: every failed and changed test\tfailed\t0\t1\t0\tthe tests could not be judged; see run.log\n' >> "$rows"
  fi
  tail -n 1 "$rows" | cut -f1,2 | tr '\t' ' ' | while read -r line; do log "$line"; done
elif [ -z "$only" ] && [ $mode != here ] && [ "$ui_selection" = PraiseLineupUITests ] && [ ! -e "$run/cut-short" ]; then
  # Only a full run that reached its end, with no stage cut short, can be rerun.
  : > "$run/complete"
fi
finish
overall=$(python3 -I "$here/nightly_summary.py" overall "$rows")
[ "$overall" = passed ]
