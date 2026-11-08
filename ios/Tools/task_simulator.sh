#!/bin/sh
# Boots, shuts down and deletes the simulator a crewmate's task uses, so idle simulators never stay on the Mac.
#
#   task_simulator.sh up     [--task <id>] [--device <type>]   create PE-<id> <type> if missing, boot it, print its id
#   task_simulator.sh down   [--task <id>] [--device <type>]   shut it down; the next up boots it again
#   task_simulator.sh delete [--task <id>] [--device <type>]   shut it down and delete it, once the task is finished
#   task_simulator.sh sweep                                    shut down every booted PE-<id> simulator no run is using
#   task_simulator.sh list                                     list the PE-<id> simulators and their state
#
# --task defaults to the id in this working copy's branch (fm/task-<id>). --device is a device type name as
# `xcrun simctl list devicetypes` prints it, default "iPhone 18 Pro". PE_SIM_RUNTIME overrides the runtime (default iOS 27.0).
# Only PE-<8 hex digits> simulators are touched, so PE-gate, the stock simulators and other names stay as they are.
# A simulator a build or test run is using is never shut down or deleted. See CLAUDE.md, "Simulators per task".
set -e

here=$(cd "$(dirname "$0")" && pwd)
runtime=${PE_SIM_RUNTIME:-com.apple.CoreSimulator.SimRuntime.iOS-27-0}

usage() {
  cat >&2 <<'EOF'
usage: task_simulator.sh up|down|delete [--task <id>] [--device <type>]
       task_simulator.sh sweep | list
EOF
  exit 2
}

# Prints the id of the simulator named exactly $1, or nothing when there is none. A line reads
# "    <name> (<id>) (<state>)", and one name can begin another ("PE-<id> iPad Pro 11-inch (M4)" and
# "PE-<id> iPad Pro 11-inch (M4) (16GB)"), so the name before the id is compared whole.
udid_named() {
  xcrun simctl list devices | awk -v n="    $1" '
    match($0, / \([0-9A-F]+-[0-9A-F]+-[0-9A-F]+-[0-9A-F]+-[0-9A-F]+\)/) && substr($0, 1, RSTART - 1) == n {
      print substr($0, RSTART + 2, RLENGTH - 3); exit }'
}

# Prints Booted or Shutdown for the simulator with id $1.
state_of() {
  xcrun simctl list devices | awk -v u="($1)" '
    index($0, u) { print (index($0, "(Booted)") ? "Booted" : "Shutdown"); exit }'
}

# Succeeds when a build or test run is using the simulator with id $1.
in_use() {
  ps -axo command | grep -E 'xcodebuild|xctest|UITests-Runner' | grep -v grep | grep -q -- "$1"
}

# Shuts down the simulator with id $1 unless a run is using it.
shut_down() {
  if in_use "$1"; then
    echo "left running: a build or test run is using $1" >&2
    return 1
  fi
  if [ "$(state_of "$1")" = Booted ]; then
    xcrun simctl shutdown "$1"
  fi
}

# Prints the identifier of the device type named exactly $device. A line reads "<name> (<identifier>)", and one
# name can begin another ("iPad Pro 11-inch (M4) (16GB)" is listed before "iPad Pro 11-inch (M4)"), so the
# identifier is read from the end of the line and the name before it is compared whole.
device_type_id() {
  xcrun simctl list devicetypes | awk -v n="$device" '
    match($0, / \([^ ()]+\)$/) && substr($0, 1, RSTART - 1) == n { print substr($0, RSTART + 2, RLENGTH - 3); exit }'
}

cmd_up() {
  name="PE-$task $device"
  udid=$(udid_named "$name")
  new=""
  if [ -z "$udid" ]; then
    type_id=$(device_type_id)
    if [ -z "$type_id" ]; then
      echo "no device type named '$device' (see xcrun simctl list devicetypes)" >&2
      exit 1
    fi
    udid=$(xcrun simctl create "$name" "$type_id" "$runtime")
    new=1
    echo "created $name" >&2
  fi
  if [ "$(state_of "$udid")" != Booted ]; then
    xcrun simctl boot "$udid"
  fi
  xcrun simctl bootstatus "$udid" -b > /dev/null
  if [ -n "$new" ]; then
    # A new simulator needs the pasteboard link closed and the keyboard kept on screen before the tests can run.
    sh "$here/close_pasteboard_link.sh" "$udid" >&2
    sh "$here/keep_keys_on_screen.sh" "$udid" >&2
  fi
  echo "$udid"
}

cmd_down() {
  udid=$(udid_named "$name")
  if [ -z "$udid" ]; then
    echo "no simulator named $name" >&2
    return 0
  fi
  shut_down "$udid"
  echo "shut down $name" >&2
}

cmd_delete() {
  udid=$(udid_named "$name")
  if [ -z "$udid" ]; then
    echo "no simulator named $name" >&2
    return 0
  fi
  shut_down "$udid"
  xcrun simctl delete "$udid"
  echo "deleted $name" >&2
}

cmd_sweep() {
  xcrun simctl list devices | grep -E '^    PE-[0-9a-f]{8} .*\(Booted\)' | while read -r line; do
    udid=$(printf '%s\n' "$line" | sed 's/.*(\([0-9A-F-]*\)) (Booted).*/\1/')
    shut_down "$udid" && echo "shut down $udid" >&2 || true
  done
}

cmd_list() {
  xcrun simctl list devices | grep -E '^    PE-' || true
}

[ $# -gt 0 ] || usage
cmd=$1
shift
case $cmd in
  up | down | delete | sweep | list) ;;
  *) usage ;;
esac

task=""
device="iPhone 18 Pro"
while [ $# -gt 0 ]; do
  case $1 in
    --task) task=$2; shift 2 ;;
    --device) device=$2; shift 2 ;;
    *) usage ;;
  esac
done

if [ "$cmd" = up ] || [ "$cmd" = down ] || [ "$cmd" = delete ]; then
  if [ -z "$task" ]; then
    task=$(git -C "$here" rev-parse --abbrev-ref HEAD 2>/dev/null | sed -n 's#^fm/task-\([0-9a-f]\{8\}\)$#\1#p')
  fi
  if ! printf '%s\n' "$task" | grep -qE '^[0-9a-f]{8}$'; then
    echo "pass --task <8-character id>: this working copy's branch is not fm/task-<id>" >&2
    exit 2
  fi
  name="PE-$task $device"
fi

case $cmd in
  up) cmd_up ;;
  down) cmd_down ;;
  delete) cmd_delete ;;
  sweep) cmd_sweep ;;
  list) cmd_list ;;
esac
