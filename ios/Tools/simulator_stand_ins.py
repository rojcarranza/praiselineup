"""The programs ScratchSimulators (test_task_simulator.py) puts on PATH in place of the Mac's own, so no test of task_simulator.sh
changes a real simulator or takes the Mac's line for heavy runs, and what ends the commands such a test started."""
import os
import subprocess

# Reads until the test ends, then kills what still runs with the test's folder on its command line: a command's whole group, or the
# process alone when it is in the test's own group. The folder comes in the environment, or this would find itself.
ENDER = """
read -r _
tries=0
while [ "$tries" -lt 50 ]; do
  left=$(/bin/ps -axww -o pid=,pgid=,args= | /usr/bin/awk 'index($0, ENVIRON["PL_FOLDER"] "/") { print ($2 == ENVIRON["PL_GROUP"]) ? $1 : "-" $2 }')
  [ -n "$left" ] || exit 0
  kill -KILL $left 2> /dev/null
  tries=$((tries + 1))
  sleep 0.1
done
exit 1
"""


def end_with_test(test, folder):
    """Ends every command started from the folder once the test ends. A killed test runs no cleanup, and its commands went on for good:
    36 runs that 18 stopped tests left waiting started 3,600 processes a second. So a process of its own holds one end of a pipe, which
    closes however the test ends; it is in a session of its own, as a time limit stops the test's whole group."""
    ender = subprocess.Popen(["/bin/sh", "-c", ENDER], env=dict(os.environ, PL_FOLDER=folder, PL_GROUP=str(os.getpgrp())),
                             stdin=subprocess.PIPE, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, start_new_session=True)
    test.addCleanup(ender.communicate)

XCRUN = """#!/bin/sh
# Stands in for xcrun simctl: prints $PL_LIST for `simctl list devices` (or fails as simctl does when
# $PL_LIST_STATUS is set) and $PL_RUNTIMES for `simctl list -j runtimes available`, and notes every other simctl
# command in $PL_MARKS. create, clone, boot, shutdown and delete change the list as simctl's would: a new simulator is listed shut
# down, and boot and shutdown change its state, one change at a time, as runs at the same time share the list. A clone has a data
# folder in $HOME, and delete removes the simulator's folder there. $PL_MARKS.looks notes the stored look each boot found, and
# $PL_MARKS.booted how many task simulators ran after it. While the file $PL_FAILED_BOOTS has a line, a boot takes it and fails,
# leaving the simulator in the state the line names. For Shutdown it prints what a Mac's simulator service logged for each of 14
# boots at a load of 400 to 900; for Booted, what simctl says of a simulator booted meanwhile outside the script. With
# $PL_BOOT_UNTIL set a boot goes on only once that file is there.
change() {
  lockf -k "$PL_LIST.lock" sh -c 'sed "$1" "$2" > "$2.new" && mv "$2.new" "$2"' sh "$1" "$PL_LIST"
}
case "$1 $2 $3" in
  "simctl list devices")
    if [ -n "$PL_LIST_STATUS" ]; then
      echo "Provided set path does not exist: $HOME/Library/Developer/CoreSimulator/Devices" >&2
      exit "$PL_LIST_STATUS"
    fi
    cat "$PL_LIST"
    exit 0 ;;
  "simctl list -j")
    cat "$PL_RUNTIMES"
    exit 0 ;;
  "simctl list devicetypes")
    echo "iPhone 18 Pro (com.apple.CoreSimulator.SimDeviceType.iPhone-18-Pro)"
    echo "iPhone 18 Pro Max (com.apple.CoreSimulator.SimDeviceType.iPhone-18-Pro-Max)"
    echo "iPhone Duo (com.apple.CoreSimulator.SimDeviceType.iPhone-Duo)"
    exit 0 ;;
esac
echo "$*" >> "$PL_MARKS"
case "$1 $2" in
  "simctl create")
    case "$3" in *"-base "*) made=$PL_BASE_UDID ;; *) made=$PL_NEW_UDID ;; esac
    echo "    $3 ($made) (Shutdown) " >> "$PL_LIST"
    echo "$made" ;;
  "simctl clone")
    echo "    $4 ($PL_NEW_UDID) (Shutdown) " >> "$PL_LIST"
    mkdir -p "$HOME/Library/Developer/CoreSimulator/Devices/$PL_NEW_UDID/data"
    echo "$PL_NEW_UDID" ;;
  "simctl boot")
    while [ -n "$PL_BOOT_UNTIL" ] && [ ! -e "$PL_BOOT_UNTIL" ]; do sleep 0.1; done
    fails=$(sed -n 1p "$PL_FAILED_BOOTS" 2> /dev/null)
    if [ -n "$fails" ]; then
      sed -i '' 1d "$PL_FAILED_BOOTS"
      if [ "$fails" = Booted ]; then
        change "s/($3) (Shutdown)/($3) (Booted)/"
        echo "Unable to boot device in current state: Booted" >&2
        exit 149
      fi
      echo "An error was encountered processing the command (domain=NSPOSIXErrorDomain, code=60):" >&2
      echo "Unable to boot the Simulator." >&2
      echo "launchd failed to respond." >&2
      exit 60
    fi
    # What the simulator finds as it starts: the light look, when one is stored.
    look="$HOME/Library/Developer/CoreSimulator/Devices/$3/data/Library/Preferences/com.apple.uikitservices.userInterfaceStyleMode.plist"
    [ ! -f "$look" ] || echo "$3 $(plutil -extract UserInterfaceStyleMode raw -o - "$look")" >> "$PL_MARKS.looks"
    change "s/($3) (Shutdown)/($3) (Booted)/"
    grep -cE '^    [A-Za-z0-9]+-[0-9a-f]{8} .*\\(Booted\\)' "$PL_LIST" >> "$PL_MARKS.booted" ;;
  "simctl shutdown") change "s/($3) (Booted)/($3) (Shutdown)/" ;;
  "simctl delete") change "/($3) /d"; rm -rf "$HOME/Library/Developer/CoreSimulator/Devices/${3:?}" ;;
  "simctl spawn") case "$*" in *"launchctl print"*) exit 1 ;; esac ;;
esac
exit 0
"""

XCODEBUILD = """#!/bin/sh
# Stands in for xcodebuild: notes its arguments in $PL_MARKS and exits with $PL_XCODEBUILD_STATUS (default 0). With
# $PL_XCODEBUILD_SIGNAL set it first sends that signal to its process group, as the load line does to stop a run.
echo "xcodebuild $*" >> "$PL_MARKS"
if [ -n "$PL_XCODEBUILD_SIGNAL" ]; then
  kill -s "$PL_XCODEBUILD_SIGNAL" 0
  sleep 5
fi
exit "${PL_XCODEBUILD_STATUS:-0}"
"""

PS = """#!/bin/sh
# Stands in for ps: reads the processes in $PL_PS, one "<pid><tab><program><tab><command line>" line each, and prints
# what task_simulator.sh asks for: every process's id and program (argv[0], as macOS ps prints comm), or one's command line.
case "$*" in
  "-axww -o pid=,comm=") awk -F '\\t' '{ printf "%5d %s\\n", $1, $2 }' "$PL_PS" ;;
  "-axww -o args=")
    awk -F '\\t' '{ print $3 }' "$PL_PS"
    # With $PL_PS_REAL set, the Mac's own processes too: the holder a run really starts, which no reading stands in for.
    [ -z "$PL_PS_REAL" ] || /bin/ps -axww -o args= ;;
  "-axww -o pid=,ppid=,time=,args=") ;;
  "-ww -o args= -p "*) awk -F '\\t' -v p="$5" '$1 == p { print $3; found = 1 } END { exit !found }' "$PL_PS" ;;
  # When a run's own process started, which ui_minutes.py asks of the Mac.
  "-o lstart= -p "*) exec /bin/ps "$@" ;;
  *) echo "ps stand-in: unexpected arguments: $*" >&2; exit 2 ;;
esac
"""

LOAD_AXI = """#!/bin/sh
# Stands in for infinitary-load-axi run --processors <n> --memory-mib <n> -- <program>: notes the request in $PL_MARKS, waits
# $PL_LINE_SECONDS and until the file $PL_LINE_UNTIL is there, the first time then boots the simulators the file $PL_TAKEN names,
# as runs that got their places while this one stood in the Mac's line, and runs the program. With $PL_LINE_STATUS set it exits
# with that status and starts nothing, as its cancel command ends a run that waits. The program learns that it holds a place there
# from INFINITARY_LOAD_HOLD, as in the Mac's line. It adds the program with its arguments to
# $PL_LINE_COMMANDS, and with $PL_LINE_ENDS set it passes the program's end on only once that file is there, as the Mac's line
# reads the run's peak memory first.
echo "line $2 $3 $4 $5" >> "$PL_MARKS"
[ -z "$PL_LINE_STATUS" ] || exit "$PL_LINE_STATUS"
sleep "${PL_LINE_SECONDS:-0}"
while [ -n "$PL_LINE_UNTIL" ] && [ ! -e "$PL_LINE_UNTIL" ]; do sleep 0.1; done
taken=$(cat "$PL_TAKEN" 2> /dev/null)
rm -f "$PL_TAKEN"
for udid in $taken; do
  lockf -k "$PL_LIST.lock" sh -c 'sed "$1" "$2" > "$2.new" && mv "$2.new" "$2"' sh "s/($udid) (Shutdown)/($udid) (Booted)/" "$PL_LIST"
done
shift 6
echo "$*" >> "$PL_LINE_COMMANDS"
export INFINITARY_LOAD_HOLD=stand-in
[ -n "$PL_LINE_ENDS" ] || exec "$@"
status=0
"$@" || status=$?
while [ ! -e "$PL_LINE_ENDS" ]; do sleep 0.1; done
exit "$status"
"""
