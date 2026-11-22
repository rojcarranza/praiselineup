#!/bin/sh
# Schedules (or removes) the nightly run with launchd: nightly_install.sh install [HH:MM] | uninstall | status
#
# The agent runs ios/Tools/nightly_ui_tests.sh from this clone at HH:MM each night (default 02:30), as the signed-in user, so it can
# post a notification. launchd runs a job missed in sleep when the Mac wakes; it does not wake the Mac, so for a Mac that sleeps at
# night schedule a wake a few minutes before: sudo pmset repeat wakeorpoweron MTWRFSU 02:25:00 (the captain's step, nothing here runs it).
# Each run's summary is commented on GitHub issue #690 ("Nightly full run results"), where the fleet picks up a failure to fix forward.
# Set PL_NIGHTLY_ISSUE=<issue number> in the environment of `install` to use another issue.
# The job runs as ProcessType Interactive, the class launchd gives apps. Without the key launchd throttles the job's CPU and I/O
# when the Mac is busy: on a Mac at a load average of 650 to 960, a 30-second CPU benchmark started as the job was before did on
# average a third of the work it did started as Interactive (1.7 to 6.5 times less in three runs), and the 19 November 2026 run
# ran out of time (issue #596). After a change here, run install again: launchd reads the job's settings only when it loads it.
# status shows the job's class as its spawn type.
set -eu

escape_xml() {
  printf '%s\n' "$1" | sed 's/&/\&amp;/g; s/</\&lt;/g; s/>/\&gt;/g'
}

here=$(cd "$(dirname "$0")" && pwd)
label=com.rojcarranza.praiselineup.nightly
plist="$HOME/Library/LaunchAgents/$label.plist"
logs="$HOME/Library/Logs/PraiseLineup"

case ${1:-} in
  install)
    time=${2:-02:30}
    hour=${time%:*}; minute=${time#*:}
    mkdir -p "$logs" "$HOME/Library/LaunchAgents"
    cat > "$plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>Label</key><string>$label</string>
  <key>ProgramArguments</key><array><string>/bin/sh</string><string>$(escape_xml "$here/nightly_ui_tests.sh")</string></array>
  <key>EnvironmentVariables</key><dict>
    <key>PATH</key><string>/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin</string>
    <key>PL_NIGHTLY_ISSUE</key><string>$(escape_xml "${PL_NIGHTLY_ISSUE:-690}")</string>
  </dict>
  <key>ProcessType</key><string>Interactive</string>
  <key>StartCalendarInterval</key><dict><key>Hour</key><integer>$((10#$hour))</integer><key>Minute</key><integer>$((10#$minute))</integer></dict>
  <key>StandardOutPath</key><string>$(escape_xml "$logs/nightly.out.log")</string>
  <key>StandardErrorPath</key><string>$(escape_xml "$logs/nightly.err.log")</string>
</dict></plist>
PLIST
    launchctl bootout "gui/$(id -u)/$label" 2> /dev/null || true
    launchctl bootstrap "gui/$(id -u)" "$plist"
    echo "scheduled at $time every night; results in ~/Library/Application Support/PraiseLineup/nightly/latest/summary.md"
    ;;
  uninstall)
    launchctl bootout "gui/$(id -u)/$label" 2> /dev/null || true
    rm -f "$plist"
    echo "nightly run removed"
    ;;
  status)
    launchctl print "gui/$(id -u)/$label" 2> /dev/null | grep -E 'state|last exit|run interval|hour|minute|spawn type' || echo "not scheduled"
    ;;
  *)
    echo "usage: nightly_install.sh install [HH:MM] | uninstall | status" >&2
    exit 2
    ;;
esac
