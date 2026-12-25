#!/bin/sh
# Boots, shuts down and deletes the simulator a crewmate's task uses, so idle simulators never stay on the Mac.
#
#   task_simulator.sh run    [--task <id>] [--device <type>] -- <program> [arguments]
#                                                              create PL-<id> <type> if missing, boot it, run the program with
#                                                              every {udid} in its arguments replaced by the simulator's id, shut
#                                                              the simulator down when the program ends, and exit with its status
#   task_simulator.sh up     [--task <id>] [--device <type>]   create PL-<id> <type> if missing, boot it, print its id
#   task_simulator.sh down   [--task <id>] [--device <type>]   shut it down; the next up or run boots it again
#   task_simulator.sh delete [--task <id>] [--device <type>]   shut it down and delete it, once the task is finished
#   task_simulator.sh sweep                                    shut down every booted PL-<id> simulator no run is using
#   task_simulator.sh list                                     list the PL-<id> simulators and their state
#   task_simulator.sh runtime [--device <type>]                print the runtime a new simulator of that type gets (PL_SIM_RUNTIME ignored), or nothing
#
# --task defaults to the id in this working copy's folder name (Infinitary's <worktrees>/<8 hex digits>), else its branch
# (fm/task-<id>). --device is a device type name as
# `xcrun simctl list devicetypes` prints it, default "iPhone 18 Pro". A new simulator runs the lowest iOS runtime this Mac
# has, iOS 27.0 or later, that can make the device: iOS 27.0 where it is installed, else the next one up, and the iPhone Duo's
# own runtime for an iPhone Duo. PL_SIM_RUNTIME names another runtime.
# Only PL-<8 hex digits> simulators are touched, so PL-gate, the stock simulators and other names stay as they are.
#
# run and up first delete the simulators of closed tasks (prune_closed_tasks), and again while they wait in the line, so no
# task has to clean up its own: a task's last simulator goes when the next task starts one on this Mac.
# run removes the app before it starts the program (remove_app.sh): what an earlier run left of it, such as a stage mode Live Activity,
# can make iOS open the app by itself in the place of a test's launch, without its arguments (issue #1297).
# A simulator a build or test run is using is never shut down or deleted. See AGENTS.md, "Simulators per task", and .claude/skills/ios-tests/SKILL.md.
# run boots the simulator only when it starts, so a run that first waits in a line for the Mac's processors and memory, as
# infinitary-load-axi run ... -- sh ios/Tools/task_simulator.sh run -- xcodebuild ... does, keeps none booted while it waits.
# At most two PL-<id> simulators run at once on this Mac, for all its tasks together. run and up boot theirs only once fewer
# than two others run; until then they wait in one line, first come, first served, and name the simulators they wait for.
# A simulator up booted keeps its place until down, or until a waiting run finds its task closed.
# run and up also set the checkout's builds to stay inside it (build_in_checkout.sh), so they go when the checkout goes.
# A simulator list that cannot be read stops every command with an error and changes nothing: under heavy load
# simctl can print a list that leaves out a simulator, and that must never read as "there is no such simulator". Only a
# command already waiting in the line keeps its place and reads the list again.
set -e

here=$(cd "$(dirname "$0")" && pwd)
root=$(cd "$here/../.." && pwd)
# The app's lowest iOS, IPHONEOS_DEPLOYMENT_TARGET in the project: a runtime below it cannot run the app.
lowest_ios=27.0
# Each booted simulator holds gigabytes of the Mac's memory.
most_running=2
# Seconds between two looks at the simulator list by the command first in the line.
poll=${PL_SIM_POLL:-5}

new=""
holder=""
said=""
ticket=""

usage() {
  cat >&2 <<'EOF'
usage: task_simulator.sh run [--task <id>] [--device <type>] -- <program> [arguments]
       task_simulator.sh up|down|delete [--task <id>] [--device <type>]
       task_simulator.sh sweep | list
EOF
  exit 2
}

# Reads `xcrun simctl list devices` into $list, and fails when simctl fails or prints no device list. Call it as a plain
# command, never inside $( ), so that set -e ends the script with it.
read_list() {
  status=0
  list=$(xcrun simctl list devices) || status=$?
  if [ "$status" -ne 0 ]; then
    echo "could not read the simulator list: xcrun simctl list devices failed (exit $status); nothing was changed, try again" >&2
    return 1
  fi
  case $list in
    "== Devices =="*) ;;
    *)
      echo "could not read the simulator list: xcrun simctl list devices printed no device list; nothing was changed, try again" >&2
      return 1
      ;;
  esac
}

# Prints the id of the simulator named exactly $1 in $list, or nothing when there is none. A line reads
# "    <name> (<id>) (<state>)", and one name can begin another ("PL-<id> iPad Pro 11-inch (M4)" and
# "PL-<id> iPad Pro 11-inch (M4) (16GB)"), so the name before the id is compared whole.
udid_named() {
  printf '%s\n' "$list" | awk -v n="    $1" '
    match($0, / \([0-9A-F]+-[0-9A-F]+-[0-9A-F]+-[0-9A-F]+-[0-9A-F]+\)/) && substr($0, 1, RSTART - 1) == n {
      print substr($0, RSTART + 2, RLENGTH - 3); exit }'
}

# Prints Booted or Shutdown for the simulator with id $1 in $list.
state_of() {
  printf '%s\n' "$list" | awk -v u="($1)" '
    index($0, u) { print (index($0, "(Booted)") ? "Booted" : "Shutdown"); exit }'
}

# Prints "<id>, <state>" for the record of a simulator named exactly $1 in the default device set on disk, or nothing
# when there is none. simctl builds its list from these records, so a record the list left out means the list was
# not read in full. A record marked deleted is one simctl is removing, and does not count.
record_named() {
  for plist in "$HOME"/Library/Developer/CoreSimulator/Devices/*/device.plist; do
    [ -f "$plist" ] || continue
    [ "$(plutil -extract name raw -o - "$plist" 2> /dev/null)" = "$1" ] || continue
    [ "$(plutil -extract isDeleted raw -o - "$plist" 2> /dev/null)" != true ] || continue
    state=$(plutil -extract state raw -o - "$plist" 2> /dev/null || true)
    case $state in
      3) state=booted ;;
      1) state="shut down" ;;
      *) state="state $state" ;;
    esac
    echo "$(basename "$(dirname "$plist")"), $state"
    return 0
  done
}

# Reads the list and sets $udid to the id of the simulator named $name, or to nothing when there is none. Fails, as
# read_list does, also when the list left out a simulator of that name that the device set holds: then the list was not
# read in full, and acting on it would leave that simulator booted, or make a second one with the same name.
find_named() {
  read_list || return 1
  udid=$(udid_named "$name")
  [ -z "$udid" ] || return 0
  record=$(record_named "$name")
  if [ -n "$record" ]; then
    echo "could not read the simulator list in full: it left out $name, which the device set holds ($record); nothing was changed, try again" >&2
    return 1
  fi
}

# Succeeds when a build or test is running on the simulator with id $1: an xcodebuild, xctest or UI test runner program
# whose command line names it, or the holder of a task_simulator.sh run on it. ps's comm is the program's own name
# (argv[0]), so only the program itself counts. A command that only names the simulator does not: a run waiting in a
# line, such as infinitary-load-axi run ... -- xcodebuild ... id=<id>, and the shell that started it hold the same words
# while nothing runs on the simulator, and a run still waiting in a line has not started its holder.
in_use() {
  if ps -axww -o args= | grep -q -- "[t]ask_simulator.sh run holds $1"; then
    return 0
  fi
  for pid in $(ps -axww -o pid=,comm= | awk '{
      program = $0; sub(/^ *[0-9]+ /, "", program); sub(/.*\//, "", program)
      if (program == "xcodebuild" || program == "xctest" || program ~ /UITests-Runner$/) print $1 }'); do
    if ps -ww -o args= -p "$pid" | grep -q -- "$1"; then
      return 0
    fi
  done
  return 1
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

# Sets $runtime to the runtime to make device type $type_id with: PL_SIM_RUNTIME when set, else the lowest available runtime,
# at or above $lowest_ios, whose supported device types include it, or to nothing when this Mac has none. It is read from
# the Mac, never assumed: one Mac can lack iOS 27.0, and only the iPhone Duo's own runtimes make an iPhone Duo. Call it
# directly, never inside $( ), so that a runtime list that cannot be read ends the script.
pick_runtime() {
  runtime=${PL_SIM_RUNTIME:-}
  [ -z "$runtime" ] || return 0
  runtimes=$(xcrun simctl list -j runtimes available)
  runtime=$(printf '%s\n' "$runtimes" | python3 -I -c '
import json, sys
def version(text):
    return tuple(int(part) for part in text.split("."))
device_type, lowest = sys.argv[1], version(sys.argv[2])
fits = [r for r in json.load(sys.stdin)["runtimes"]
        if version(r["version"]) >= lowest and any(t["identifier"] == device_type for t in r["supportedDeviceTypes"])]
if fits:
    print(min(fits, key=lambda r: version(r["version"]))["identifier"])
' "$type_id" "$lowest_ios")
}

# Deletes the simulators of closed tasks: a PL-<8 hex digits> simulator whose task has no working copy in any of
# Infinitary's worktrees folders on this Mac, and that no build or test run is using. Changes nothing when none of the
# folders exists, as then a missing working copy says nothing about the task. Other names are never touched.
prune_closed_tasks() {
  base="$HOME/Library/Application Support/infinitary"
  [ -d "$base/worktrees" ] || [ -d "$base/work/worktrees" ] || [ -d "$base/window-profile/worktrees" ] || return 0
  printf '%s\n' "$list" | awk '
    /^    PL-[0-9a-f]{8} / && match($0, / \([0-9A-F]+-[0-9A-F]+-[0-9A-F]+-[0-9A-F]+-[0-9A-F]+\)/) {
      print substr($0, 8, 8), substr($0, RSTART + 2, RLENGTH - 3) }' | while read -r id old; do
    [ "$id" != "$task" ] || continue
    [ ! -d "$base/worktrees/$id" ] || continue
    [ ! -d "$base/work/worktrees/$id" ] || continue
    [ ! -d "$base/window-profile/worktrees/$id" ] || continue
    if shut_down "$old" 2> /dev/null && xcrun simctl delete "$old"; then
      echo "deleted the simulator of closed task $id" >&2
    fi
  done
}

# Creates the simulator named $name, leaving its id in $udid.
create_named() {
  type_id=$(device_type_id)
  if [ -z "$type_id" ]; then
    echo "no device type named '$device' (see xcrun simctl list devicetypes)" >&2
    exit 1
  fi
  pick_runtime
  if [ -z "$runtime" ]; then
    echo "no runtime on this Mac of iOS $lowest_ios or later can make the device type '$device' (see xcrun simctl list runtimes); $name was not created" >&2
    exit 1
  fi
  udid=$(xcrun simctl create "$name" "$type_id" "$runtime")
  new=1
  echo "created $name on $runtime" >&2
}

# Prints the name of each task simulator that is running, the one named $name aside: those $list shows, and those it left
# out whose record in the device set says they run (state 1 is shut down, 0 being made).
others_running() {
  printf '%s\n' "$list" |
    sed -nE 's/^    (PL-[0-9a-f]{8} .*) \([0-9A-F-]{36}\) \((Booted|Booting|Shutting Down)\).*/\1/p' | grep -vxF -- "$name" || true
  for plist in "$HOME"/Library/Developer/CoreSimulator/Devices/*/device.plist; do
    [ -f "$plist" ] || continue
    id=${plist%/device.plist}
    case $list in *"(${id##*/})"*) continue ;; esac
    other=$(plutil -extract name raw -o - "$plist" 2> /dev/null || true)
    printf '%s\n' "$other" | grep -qE '^PL-[0-9a-f]{8} ' && [ "$other" != "$name" ] || continue
    [ "$(plutil -extract isDeleted raw -o - "$plist" 2> /dev/null)" != true ] || continue
    case $(plutil -extract state raw -o - "$plist" 2> /dev/null) in 2 | 3 | 4) echo "$other" ;; esac
  done
}

# Prints $1 once, not at every look, while the command waits in the line.
say_waiting() {
  [ "$1" = "$said" ] || echo "waiting in line: $1" >&2
  said=$1
}

# Joins the end of the line and returns at its front. Each command in the line has a numbered ticket file, locked on
# descriptor 8 until leave_line, and waits for every ticket ahead of its own to be let go. The Mac lets a lock go when its
# holder ends, however it ends, so a stopped command never blocks the line. One lock that all wait for would not do:
# lockf lets its waiters in out of order.
join_line() {
  line="$HOME/Library/Caches/praiselineup/task-simulators"
  mkdir -p "$line"
  exec 9>> "$line/lock"
  lockf -s 9
  ahead=$(find "$line" -name '[0-9]*' -exec basename {} \; | sort -n)
  ticket=$(($(printf '%s\n' "$ahead" | tail -n 1) + 1))
  exec 8>> "$line/$ticket"
  lockf -s 8
  exec 9>&-
  for number in $ahead; do
    if ! lockf -k -n -s -t 0 "$line/$number" true && [ -e "$line/$number" ]; then
      say_waiting "another run is ahead"
      lockf -k -n -s "$line/$number" true || true
    fi
    rm -f "$line/$number"
  done
}

leave_line() {
  [ -n "$ticket" ] || return 0
  rm -f "$line/$ticket"
  exec 8>&-
}

# Deletes closed tasks' simulators, then returns once the simulator named $name may boot: it runs already, or fewer than
# $most_running others do. The command stays at the front of the line until leave_line, after its boot, so no two commands
# count the same free place.
take_place() {
  prune_closed_tasks
  [ "$(state_of "$udid")" != Booted ] || return 0
  join_line
  while :; do
    if ! find_named 2> /dev/null; then
      say_waiting "could not read the simulator list, reading it again"
    else
      [ "$(state_of "$udid")" != Booted ] || return 0
      running=$(others_running)
      [ "$(printf '%s\n' "$running" | grep -c .)" -ge "$most_running" ] || return 0
      say_waiting "at most $most_running task simulators run at once on this Mac, and these are running: $(printf '%s\n' "$running" | paste -s -d , - | sed 's/,/, /g')"
      prune_closed_tasks
    fi
    sleep "$poll"
  done
}

# Boots the simulator take_place let in, or creates it when $udid is empty, leaving its id in $udid.
boot_named() {
  [ -n "$udid" ] || create_named
  if [ -n "$new" ] || [ "$(state_of "$udid")" != Booted ]; then
    xcrun simctl boot "$udid"
  fi
  leave_line
  xcrun simctl bootstatus "$udid" -b > /dev/null
  if [ -n "$new" ]; then
    # A new simulator needs the pasteboard link closed and the keyboard kept on screen before the tests can run.
    sh "$here/close_pasteboard_link.sh" "$udid" >&2
    sh "$here/keep_keys_on_screen.sh" "$udid" >&2
  fi
}

cmd_up() {
  find_named
  sh "$here/build_in_checkout.sh"
  take_place
  boot_named
  echo "$udid"
}

# Shuts down the simulator named $name as down does, once run's program has ended or a signal stopped it. A subshell
# reads the list again, so a list that cannot be read keeps the program's exit status and says what is left to do.
finish_run() {
  if [ -n "$holder" ]; then
    kill "$holder" 2> /dev/null || true
    wait "$holder" 2> /dev/null || true
  fi
  if ! (find_named && { [ -z "$udid" ] || shut_down "$udid"; }); then
    echo "$name may still be booted: run task_simulator.sh down once nothing runs on it" >&2
  fi
}

cmd_run() {
  find_named
  sh "$here/build_in_checkout.sh"
  # Before the traps: a run stopped while it waits has no simulator to shut down.
  take_place
  trap finish_run EXIT
  trap 'exit 129' HUP
  trap 'exit 130' INT
  trap 'exit 143' TERM
  [ -n "$udid" ] || create_named
  # Marks the simulator as in use from its boot until the run shuts it down, steps between programs included, and ends
  # by itself within a second if the run is killed. It lets go of descriptor 8, or it would hold the line for the whole run.
  sh -c 'while kill -0 "$1" 2> /dev/null; do sleep 1; done' "task_simulator.sh run holds $udid" "$$" 8>&- &
  holder=$!
  boot_named
  sh "$here/remove_app.sh" "$udid"
  echo "running on $name ($udid)" >&2
  # Replaces every {udid} in the program's arguments with the simulator's id; set -- keeps each argument whole.
  for arg in "$@"; do
    shift
    case $arg in
      *'{udid}'*) arg=$(printf '%s\n' "$arg" | sed "s/{udid}/$udid/g") ;;
    esac
    set -- "$@" "$arg"
  done
  status=0
  "$@" || status=$?
  exit "$status"
}

cmd_down() {
  find_named
  if [ -z "$udid" ]; then
    echo "no simulator named $name" >&2
    return 0
  fi
  shut_down "$udid"
  echo "shut down $name" >&2
}

cmd_delete() {
  find_named
  if [ -z "$udid" ]; then
    echo "no simulator named $name" >&2
    return 0
  fi
  shut_down "$udid"
  xcrun simctl delete "$udid"
  echo "deleted $name" >&2
}

cmd_sweep() {
  read_list
  printf '%s\n' "$list" | grep -E '^    PL-[0-9a-f]{8} .*\(Booted\)' | while read -r line; do
    udid=$(printf '%s\n' "$line" | sed 's/.*(\([0-9A-F-]*\)) (Booted).*/\1/')
    shut_down "$udid" && echo "shut down $udid" >&2 || true
  done
}

# Prints the runtime a new simulator of $device would get, for make_gate_simulator.sh, so the gate's base simulator and the tasks'
# own use one pick and one lowest iOS.
cmd_runtime() {
  type_id=$(device_type_id)
  [ -n "$type_id" ] || return 0
  PL_SIM_RUNTIME=""
  pick_runtime
  [ -z "$runtime" ] || echo "$runtime"
}

cmd_list() {
  read_list
  printf '%s\n' "$list" | grep -E '^    PL-' || true
}

[ $# -gt 0 ] || usage
cmd=$1
shift
case $cmd in
  run | up | down | delete | sweep | list | runtime) ;;
  *) usage ;;
esac

task=""
device="iPhone 18 Pro"
program=""
while [ $# -gt 0 ]; do
  case $1 in
    --task) task=$2; shift 2 ;;
    --device) device=$2; shift 2 ;;
    --) [ "$cmd" = run ] || usage; program=1; shift; break ;;
    *) usage ;;
  esac
done
if [ "$cmd" = run ] && { [ -z "$program" ] || [ $# -eq 0 ]; }; then
  usage
fi

if [ "$cmd" = run ] || [ "$cmd" = up ] || [ "$cmd" = down ] || [ "$cmd" = delete ]; then
  if [ -z "$task" ]; then
    task=$(basename "$root" | sed -n 's#^\([0-9a-f]\{8\}\)$#\1#p')
  fi
  if [ -z "$task" ]; then
    task=$(git -C "$here" rev-parse --abbrev-ref HEAD 2>/dev/null | sed -n 's#^fm/task-\([0-9a-f]\{8\}\)$#\1#p')
  fi
  if ! printf '%s\n' "$task" | grep -qE '^[0-9a-f]{8}$'; then
    echo "pass --task <8-character id>: this working copy's folder is not named by a task id and its branch is not fm/task-<id>" >&2
    exit 2
  fi
  name="PL-$task $device"
fi

case $cmd in
  run) cmd_run "$@" ;;
  up) cmd_up ;;
  down) cmd_down ;;
  delete) cmd_delete ;;
  sweep) cmd_sweep ;;
  list) cmd_list ;;
  runtime) cmd_runtime ;;
esac
