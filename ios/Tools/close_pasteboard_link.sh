#!/bin/sh
# Closes a simulator's pasteboard link to the Mac: close_pasteboard_link.sh <udid>
#
# Device Hub, Xcode's simulator viewer, keeps the Mac's clipboard and every booted simulator's pasteboard in step through this daemon, in both
# directions, and the keyboard then offers what arrived as a paste suggestion, where a test picture can catch it (task PREB-50). The scheme's
# test pre-action runs this for its destination. It stays closed across reboots and erases.
#
# To open it by hand: xcrun simctl spawn <udid> launchctl enable user/foreground/com.apple.coredevice.dtpasteboardd, then reboot the simulator.
set -e

udid=$1
job=user/foreground/com.apple.coredevice.dtpasteboardd

xcrun simctl bootstatus "$udid" -b > /dev/null
xcrun simctl spawn "$udid" launchctl disable "$job"
# A simulator closed earlier has no daemon to stop.
xcrun simctl spawn "$udid" launchctl bootout "$job" 2> /dev/null || true

# bootout can answer before the daemon has gone, and anything written to a live daemon's pasteboard replaces the Mac's clipboard. So nothing
# below runs until the job has gone.
tries=0
while xcrun simctl spawn "$udid" launchctl print "$job" > /dev/null 2>&1; do
	tries=$((tries + 1))
	if [ "$tries" -eq 60 ]; then
		echo "close_pasteboard_link: the pasteboard daemon on $udid did not stop." >&2
		exit 1
	fi
	sleep 1
done

# The daemon's mark outlives it. PasteboardLinkCheck reads this, and a daemon that comes back sets it again.
xcrun simctl spawn "$udid" notifyutil -s com.apple.coredevice.pasteboard.active 0 > /dev/null
# Whatever already came across. An empty copy leaves an item with no text.
printf '' | xcrun simctl pbcopy "$udid"
