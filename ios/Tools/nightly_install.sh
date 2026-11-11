#!/bin/sh
# Schedules (or removes) the nightly run with launchd: nightly_install.sh install [HH:MM] | uninstall | status
#
# The agent runs ios/Tools/nightly_ui_tests.sh from this clone at HH:MM each night (default 02:30), as the signed-in user, so it can
# post a notification. launchd runs a job missed in sleep when the Mac wakes; it does not wake the Mac, so for a Mac that sleeps at
# night schedule a wake a few minutes before: sudo pmset repeat wakeorpoweron MTWRFSU 02:25:00 (the captain's step, nothing here runs it).
# Set PL_NIGHTLY_ISSUE=<GitHub issue number> in the environment of `install` to also comment the result on that issue.
set -eu

escape_xml() {
  printf '%s\n' "$1" | sed 's/&/\&amp;/g; s/</\&lt;/g; s/>/\&gt;/g'
}

here=$(cd "$(dirname "$0")" && pwd)
label=com.rojcarranza.praiselineup.nightly
plist="$HOME/Library/LaunchAgents/$label.plist"
logs="$HOME/Library/Logs/PraiseLineup"

# The job was com.playskillfully.nightly, then com.rojcarranza.jubal.nightly, before the PraiseLineup rename; take both off
# launchd so it never runs twice.
retire_old_label() {
  for old in com.playskillfully.nightly com.rojcarranza.jubal.nightly; do
    launchctl bootout "gui/$(id -u)/$old" 2> /dev/null || true
    rm -f "$HOME/Library/LaunchAgents/$old.plist"
  done
}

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
    <key>PL_NIGHTLY_ISSUE</key><string>$(escape_xml "${PL_NIGHTLY_ISSUE:-}")</string>
  </dict>
  <key>StartCalendarInterval</key><dict><key>Hour</key><integer>$((10#$hour))</integer><key>Minute</key><integer>$((10#$minute))</integer></dict>
  <key>StandardOutPath</key><string>$(escape_xml "$logs/nightly.out.log")</string>
  <key>StandardErrorPath</key><string>$(escape_xml "$logs/nightly.err.log")</string>
</dict></plist>
PLIST
    launchctl bootout "gui/$(id -u)/$label" 2> /dev/null || true
    retire_old_label
    launchctl bootstrap "gui/$(id -u)" "$plist"
    echo "scheduled at $time every night; results in ~/Library/Application Support/PraiseLineup/nightly/latest/summary.md"
    ;;
  uninstall)
    launchctl bootout "gui/$(id -u)/$label" 2> /dev/null || true
    retire_old_label
    rm -f "$plist"
    echo "nightly run removed"
    ;;
  status)
    launchctl print "gui/$(id -u)/$label" 2> /dev/null | grep -E 'state|last exit|run interval|hour|minute' || echo "not scheduled"
    ;;
  *)
    echo "usage: nightly_install.sh install [HH:MM] | uninstall | status" >&2
    exit 2
    ;;
esac
