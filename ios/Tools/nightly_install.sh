#!/bin/sh
# Schedules (or removes) the full run with launchd: nightly_install.sh install | uninstall | status
#
# The agent starts ios/Tools/nightly_ui_tests.sh from this clone once a night at 1:00 AM, the Mac's local time (StartCalendarInterval
# Hour 1, Minute 0; PLS-994), as the signed-in user, so it can post a notification. The script decides whether to run: it stops at once
# when the newest origin/main already has a result or when a run holds the lock, so a night with no new commit runs nothing, and it tests
# only the newest main. A run on request is the same script started by hand on this Mac (sh ios/Tools/nightly_ui_tests.sh), which also
# tests the newest main; release.py upload keeps defaulting to the newest passed commit. launchd does not start a job while the Mac
# sleeps and runs it once on waking; for a Mac that sleeps, keeping it awake is the captain's step, nothing here does it.
# More than one Mac may have the job (PLS-993). The job starts the script with --scheduled: each Mac's 1:00 AM start waits while that
# Mac is busy and claims the newest main on GitHub once it is free, and the Macs that find it claimed or finished there stand down, so
# the night has one run, on a Mac that was free when it began (nightly_ui_tests.sh says how long a busy Mac waits). Install the job on
# each Mac that should share the nights; status shows what the last start decided on this Mac.
# Each run's summary is commented on GitHub issue #690 ("Nightly full run results"), where the fleet picks up a failure to fix forward.
# Set PL_NIGHTLY_ISSUE=<issue number> in the environment of `install` to use another issue. The job comments through the gh-axi the shell
# that runs `install` finds (gh-axi runs gh underneath, so gh must be found too), so run it where `gh-axi` works; status says when the newest run's summary did not reach the issue, and why.
# The job runs as ProcessType Interactive, the class launchd gives apps. Without the key launchd throttles the job's CPU and I/O
# when the Mac is busy: on a Mac at a load average of 650 to 960, a 30-second CPU benchmark started as the job was before did on
# average a third of the work it did started as Interactive (1.7 to 6.5 times less in three runs), and the 19 November 2026 run
# ran out of time (issue #596). After a change here, run install again: launchd reads the job's settings only when it loads it.
# status shows the job's class as its spawn type.
# Unloading the job stops the run it started: launchd sends it SIGTERM and kills it once the job's ExitTimeOut has passed. On 6 December
# 2026 an install unloaded the job 2 hours into a run: the server's Thread Sanitizer stage became a failed row "stopped by SIGTERM", and
# launchd's default of 5 s killed the run while it posted its summary, so no commit status was put and its clones, checkouts and lock
# stayed. So install and uninstall refuse while the job is running, and a run launchd stops for another reason (a logout, a shutdown)
# has ExitTimeOut, 120 s, to post its result and clean up.
set -eu

escape_xml() {
  printf '%s\n' "$1" | sed 's/&/\&amp;/g; s/</\&lt;/g; s/>/\&gt;/g'
}

here=$(cd "$(dirname "$0")" && pwd)
label=com.rojcarranza.praiselineup.nightly
plist="$HOME/Library/LaunchAgents/$label.plist"
logs="$HOME/Library/Logs/PraiseLineup"
nightly_home="$HOME/Library/Application Support/PraiseLineup/nightly"   # the job's folder: the job is given no PL_NIGHTLY_HOME

# refuse_while_running <command>: exits 3, changing nothing, when launchd says the job is running now (its top-level state line; the
# lines of its endpoints are indented further). A scheduled start that waits for a busy Mac counts too: unloading it loses the night here.
refuse_while_running() {
  job=$(launchctl print "gui/$(id -u)/$label" 2> /dev/null || true)
  [ "$(printf '%s\n' "$job" | sed -n 's/^	state = //p' | head -n 1)" = running ] || return 0
  pid=$(printf '%s\n' "$job" | sed -n 's/^	pid = //p' | head -n 1)
  echo "the nightly job is running (process ${pid:-unknown}), and $1 would stop it; run $1 again once it has ended (status shows its state)" >&2
  exit 3
}

case ${1:-} in
  install)
    refuse_while_running install
    mkdir -p "$logs" "$HOME/Library/LaunchAgents"
    # launchd gives the job only the PATH written here. On a Mac with gh from nix-darwin it is in /run/current-system/sw/bin, outside
    # the list below, and the first run there could not comment its summary. So the folders this shell finds gh-axi and gh in go on
    # the end of the list, gh-axi's first: last, so they never change which git, python3 or xcrun the run uses. gh stays on the PATH
    # because gh-axi runs it underneath. infinitary-axi, the command that puts a note about a failed run into Infinitary's inbox (PLS-813),
    # goes in the same way, before them, and so does infisical, which the release archive stage's id writers run (PLS-868).
    job_path=/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin
    for tool in infinitary-axi infisical gh-axi gh; do
      found=$(command -v "$tool" || true)
      case $found in
        /*) tool_dir=$(dirname "$found")
            case ":$job_path:" in *":$tool_dir:"*) ;; *) job_path="$job_path:$tool_dir" ;; esac ;;
      esac
    done
    cat > "$plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>Label</key><string>$label</string>
  <key>ProgramArguments</key><array><string>/bin/sh</string><string>$(escape_xml "$here/nightly_ui_tests.sh")</string><string>--scheduled</string></array>
  <key>EnvironmentVariables</key><dict>
    <key>PATH</key><string>$(escape_xml "$job_path")</string>
    <key>PL_NIGHTLY_ISSUE</key><string>$(escape_xml "${PL_NIGHTLY_ISSUE:-690}")</string>
  </dict>
  <key>ProcessType</key><string>Interactive</string>
  <key>ExitTimeOut</key><integer>120</integer>
  <key>StartCalendarInterval</key><dict><key>Hour</key><integer>1</integer><key>Minute</key><integer>0</integer></dict>
  <key>StandardOutPath</key><string>$(escape_xml "$logs/nightly.out.log")</string>
  <key>StandardErrorPath</key><string>$(escape_xml "$logs/nightly.err.log")</string>
</dict></plist>
PLIST
    launchctl bootout "gui/$(id -u)/$label" 2> /dev/null || true
    launchctl bootstrap "gui/$(id -u)" "$plist"
    # The runner Mac that took over the job on 28 November 2026 had no infisical, and nothing said so until every run's archive row failed.
    command -v infisical > /dev/null ||
      echo "warning: this shell finds no infisical, so each run's \"Release archive, unsigned\" row will fail. Install the Infisical command, give the nightly its own Infisical login (docs/SECRETS.md) and run install again." >&2
    echo "starts at 1:00 AM when main has a new commit and runs it unless another Mac claimed it first; results in ~/Library/Application Support/PraiseLineup/nightly/latest/summary.md"
    ;;
  uninstall)
    refuse_while_running uninstall
    launchctl bootout "gui/$(id -u)/$label" 2> /dev/null || true
    rm -f "$plist"
    echo "nightly run removed"
    ;;
  status)
    launchctl print "gui/$(id -u)/$label" 2> /dev/null | grep -E 'state|last exit|exit timeout|calendarinterval|Hour|Minute|run interval|spawn type' || echo "not scheduled"
    # What the newest start decided (ran here, stood down for another Mac, or could not reach GitHub), the newest full run's result, and
    # the reason its summary did not reach the results issue when it did not.
    if [ -f "$nightly_home/last-start" ]; then echo "last start: $(cat "$nightly_home/last-start")"; fi
    if [ -f "$nightly_home/latest/result" ]; then echo "latest run: $(cat "$nightly_home/latest/result")"; fi
    if [ -f "$nightly_home/latest/not-posted" ]; then cat "$nightly_home/latest/not-posted"; fi
    ;;
  *)
    echo "usage: nightly_install.sh install | uninstall | status" >&2
    exit 2
    ;;
esac
