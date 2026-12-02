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
#
# --task defaults to the id in this working copy's folder name (Infinitary's <worktrees>/<8 hex digits>), else its branch
# (fm/task-<id>). --device is a device type name as
# `xcrun simctl list devicetypes` prints it, default "iPhone 18 Pro". A new simulator runs the lowest iOS runtime this Mac
# has, iOS 27.0 or later, that can make the device: iOS 27.0 where it is installed, else the next one up, and the iPhone Duo's
# own runtime for an iPhone Duo. PL_SIM_RUNTIME names another runtime.
# Only PL-<8 hex digits> simulators are touched, so PL-gate, the stock simulators and other names stay as they are.
#
# In a no-mistakes gate run, whose agents work in a run worktree on no branch, run, up, down and delete act on the run's own
# simulator, PL-run <run id> <type>, and in a run worktree up first deletes the PL-run simulators of runs that have finished.
# There --task and sweep are refused: a gate run's agent that installs, tests or shuts down on a task's simulator ends that
# task's app mid-test.
# Outside a gate run, run and up first delete the simulators of closed tasks (prune_closed_tasks), so no task has to clean up
# its own: a task's last simulator goes when the next task starts one on this Mac.
# A simulator a build or test run is using is never shut down or deleted. See CLAUDE.md, "Simulators per task", and .claude/skills/ios-tests/SKILL.md.
# run boots the simulator only when it starts, so a run that first waits in a line for the Mac's processors and memory, as
# infinitary-load-axi run ... -- sh ios/Tools/task_simulator.sh run -- xcodebuild ... does, keeps none booted while it waits.
# A simulator list that cannot be read stops every command with an error and changes nothing: under heavy load
# simctl can print a list that leaves out a simulator, and that must never read as "there is no such simulator".
set -e

here=$(cd "$(dirname "$0")" && pwd)
root=$(cd "$here/../.." && pwd)
# The app's lowest iOS, IPHONEOS_DEPLOYMENT_TARGET in the project: a runtime below it cannot run the app.
lowest_ios=27.0

# The run id when this working copy is a gate run's worktree, <gate home>/worktrees/<repository id>/<run id>, or when the gate's
# agent marker is set; empty otherwise. .claude/hooks/gate_simulators.py reads the run id the same way.
gate_run=""
run_dir=""
new=""
holder=""
case "$root/" in
  */.no-mistakes/worktrees/*/*/ | "${NM_HOME:-$HOME/.no-mistakes}"/worktrees/*/*/) gate_run=$(basename "$root"); run_dir=1 ;;
esac
if [ -z "$gate_run" ] && [ -n "${NO_MISTAKES_GATE:-}" ]; then
  gate_run=$(basename "$root")
  # The marker-only case does not prune, because the folder beside the working copy then holds no run worktrees
  # and every other run's simulator would look finished.
fi

usage() {
  cat >&2 <<'EOF'
usage: task_simulator.sh run [--task <id>] [--device <type>] -- <program> [arguments]
       task_simulator.sh up|down|delete [--task <id>] [--device <type>]
       task_simulator.sh sweep | list
EOF
  exit 2
}

# Reads `xcrun simctl list devices` into $list, once per command, and stops the script when simctl fails or prints
# no device list. Call it directly, never inside $( ), so that its exit ends the script and not only a subshell.
read_list() {
  status=0
  list=$(xcrun simctl list devices) || status=$?
  if [ "$status" -ne 0 ]; then
    echo "could not read the simulator list: xcrun simctl list devices failed (exit $status); nothing was changed, try again" >&2
    exit 1
  fi
  case $list in
    "== Devices =="*) ;;
    *)
      echo "could not read the simulator list: xcrun simctl list devices printed no device list; nothing was changed, try again" >&2
      exit 1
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

# Reads the list and sets $udid to the id of the simulator named $name, or to nothing when there is none. Stops the
# script when the list left out a simulator of that name that the device set holds: then the list was not read in
# full, and acting on it would leave that simulator booted, or make a second one with the same name.
find_named() {
  read_list
  udid=$(udid_named "$name")
  [ -z "$udid" ] || return 0
  record=$(record_named "$name")
  if [ -n "$record" ]; then
    echo "could not read the simulator list in full: it left out $name, which the device set holds ($record); nothing was changed, try again" >&2
    exit 1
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

# Deletes the simulators of gate runs that have finished: a PL-run <run id> simulator whose run worktree is gone from
# every repository's folder of this gate, <gate home>/worktrees/*/<run id>, and that no build or test run is using.
# Another run's simulator stays while that run lasts, also when the run is of another clone's gate on this Mac.
prune_finished_runs() {
  printf '%s\n' "$list" | awk '
    /^    PL-run [^ ]+ / && match($0, / \([0-9A-F]+-[0-9A-F]+-[0-9A-F]+-[0-9A-F]+-[0-9A-F]+\)/) {
      split($0, words, " "); print words[2], substr($0, RSTART + 2, RLENGTH - 3) }' | while read -r run old; do
    [ "$run" != "$gate_run" ] || continue
    for dir in "$(dirname "$(dirname "$root")")"/*/"$run"; do
      [ -d "$dir" ] && continue 2
    done
    if shut_down "$old" 2> /dev/null && xcrun simctl delete "$old"; then
      echo "deleted the simulator of finished gate run $run" >&2
    fi
  done
}

# Deletes the simulators of closed tasks: a PL-<8 hex digits> simulator whose task has no working copy in either of
# Infinitary's worktrees folders on this Mac, and that no build or test run is using. Changes nothing when neither folder
# exists, as then a missing working copy says nothing about the task. Other names are never touched.
prune_closed_tasks() {
  base="$HOME/Library/Application Support/infinitary"
  [ -d "$base/worktrees" ] || [ -d "$base/work/worktrees" ] || return 0
  printf '%s\n' "$list" | awk '
    /^    PL-[0-9a-f]{8} / && match($0, / \([0-9A-F]+-[0-9A-F]+-[0-9A-F]+-[0-9A-F]+-[0-9A-F]+\)/) {
      print substr($0, 8, 8), substr($0, RSTART + 2, RLENGTH - 3) }' | while read -r id old; do
    [ "$id" != "$task" ] || continue
    [ ! -d "$base/worktrees/$id" ] || continue
    [ ! -d "$base/work/worktrees/$id" ] || continue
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

# Boots the simulator find_named found, or creates it when $udid is empty, leaving its id in $udid.
boot_named() {
  if [ -n "$run_dir" ]; then
    prune_finished_runs
  elif [ -z "$gate_run" ]; then
    prune_closed_tasks
  fi
  [ -n "$udid" ] || create_named
  if [ -n "$new" ] || [ "$(state_of "$udid")" != Booted ]; then
    xcrun simctl boot "$udid"
  fi
  xcrun simctl bootstatus "$udid" -b > /dev/null
  if [ -n "$new" ]; then
    # A new simulator needs the pasteboard link closed and the keyboard kept on screen before the tests can run.
    sh "$here/close_pasteboard_link.sh" "$udid" >&2
    sh "$here/keep_keys_on_screen.sh" "$udid" >&2
  fi
}

cmd_up() {
  find_named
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
  trap finish_run EXIT
  trap 'exit 129' HUP
  trap 'exit 130' INT
  trap 'exit 143' TERM
  [ -n "$udid" ] || create_named
  # Marks the simulator as in use from its boot until the run shuts it down, steps between programs included, and ends
  # by itself within a second if the run is killed.
  sh -c 'while kill -0 "$1" 2> /dev/null; do sleep 1; done' "task_simulator.sh run holds $udid" "$$" &
  holder=$!
  boot_named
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

cmd_list() {
  read_list
  printf '%s\n' "$list" | grep -E '^    PL-' || true
}

[ $# -gt 0 ] || usage
cmd=$1
shift
case $cmd in
  run | up | down | delete | sweep | list) ;;
  *) usage ;;
esac

task=""
task_given=""
device="iPhone 18 Pro"
program=""
while [ $# -gt 0 ]; do
  case $1 in
    --task) task=$2; task_given=1; shift 2 ;;
    --device) device=$2; shift 2 ;;
    --) [ "$cmd" = run ] || usage; program=1; shift; break ;;
    *) usage ;;
  esac
done
if [ "$cmd" = run ] && { [ -z "$program" ] || [ $# -eq 0 ]; }; then
  usage
fi

if [ -n "$gate_run" ]; then
  if [ -n "$task_given" ] || [ "$cmd" = sweep ]; then
    echo "refused in gate run $gate_run: a gate run's agent uses only its run's own simulator, PL-run $gate_run <device>." >&2
    echo "PL-<task id> simulators belong to crewmates' tasks, and an install, a test or a shutdown there ends their app mid-test." >&2
    echo "Run task_simulator.sh up, down or delete without --task (add --device \"<type>\" for another device)." >&2
    exit 2
  fi
  if [ "$cmd" = run ] || [ "$cmd" = up ] || [ "$cmd" = down ] || [ "$cmd" = delete ]; then
    name="PL-run $gate_run $device"
  fi
elif [ "$cmd" = run ] || [ "$cmd" = up ] || [ "$cmd" = down ] || [ "$cmd" = delete ]; then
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
esac
