#!/bin/sh
# Boots, shuts down and deletes the simulator a crewmate's task uses, and keeps it booted between runs while no one else
# needs its place.
#
#   task_simulator.sh run    [--task <id>] [--device <type>] [--second] [--stock] [--no-udid] [--processors <n> --memory-mib <n>] -- <program> [arguments]
#                                                              create PL-<id> <type> if missing, boot it, run the program with
#                                                              every {udid} in its arguments replaced by the simulator's id, leave
#                                                              the simulator booted when the program ends, and exit with its
#                                                              status; with --processors and --memory-mib, wait for a simulator
#                                                              place first and only then in the Mac's line (infinitary-load-axi);
#                                                              refused with exit 2 when no argument holds {udid}, unless --no-udid
#                                                              says that the program needs no id
#   task_simulator.sh up     [--task <id>] [--device <type>]   create PL-<id> <type> if missing, boot it, print its id
#   task_simulator.sh down   [--task <id>] [--device <type>]   shut it down; the next up or run boots it again
#   task_simulator.sh delete [--task <id>] [--device <type>]   shut it down and delete it, once the task is finished
#   task_simulator.sh sweep                                    shut down every booted PL-<id> or base simulator no run is using
#   task_simulator.sh expire                                   shut down the simulators that runs left booted $idle_limit seconds ago or longer
#   task_simulator.sh list                                     list the PL-<id> simulators and their state
#   task_simulator.sh runtime [--device <type>] [--ios <v>]    print the runtime a new simulator of that type gets (PL_SIM_RUNTIME ignored), or nothing;
#                                                              with --ios 27.3, this Mac's runtime of that iOS version, or nothing when it has none
#
# --second is the task's second simulator of that device, "PL-<id> <type> 2", for a task that runs on two at once
# (compare_screenshots.sh --two). It takes one of the Mac's places like any other, and up, down and delete take --second too.
# --stock is a simulator of the task's own with every iOS service on, "PL-<id> <type> stock": all others boot without the services no
# test needs (slim_simulators.sh). up, down and delete take it too.
# --task defaults to the id in this working copy's folder name (Infinitary's <worktrees>/<8 hex digits>), else its branch
# (fm/task-<id>). --device is a device type name as
# `xcrun simctl list devicetypes` prints it, or iphone or ipad for the devices ios_project.sh names; the default is iphone.
# A new simulator runs the lowest iOS runtime this Mac
# has, lowest_ios or later, that can make the device: iOS 27.0 where it is installed, else the next one up, and the iPhone Duo's
# own runtime for an iPhone Duo. PL_SIM_RUNTIME names another runtime.
# The project's facts are in ios_project.sh beside this script. PL below, in names and in PL_SIM_ settings, is its prefix.
# A new simulator is a copy of "PL-base <runtime> <type>", which is made once on this Mac: created, booted, left to settle
# and shut down. A copy of a settled simulator first boots at the cost of a later boot, a newly created one at about twice it.
# Only PL-<8 hex digits> and PL-base simulators are touched, so PL-gate, the stock simulators and other names stay as they are,
# except that run, up and expire shut down, and never delete, a task simulator of another app that uses this script when no run
# is using it and it waits or its task is closed: it would keep a place in the limit below that all apps share.
#
# run and up first delete the simulators of closed tasks (prune_closed_tasks), and again while they wait in the line, so no
# task has to clean up its own: a task's last simulator goes when the next task starts one on this Mac.
# run removes the app before it starts the program (remove_app.sh): what an earlier run left of it, such as a stage mode Live Activity,
# can make iOS open the app by itself in the place of a test's launch, without its arguments (issue #1297).
# A run waits until any other run on its simulator has ended, as removing the app would end the one that run is testing. It holds
# no place, turn or memory of the Mac's line meanwhile. An up, and a run started inside a run on the same simulator, do not wait: that
# run would wait for them in turn.
# A simulator a build or test run is using is never shut down or deleted. See AGENTS.md, "Simulators per task", and .claude/skills/ios-tests/SKILL.md.
# A simulator a run left booted is waiting: a boot costs several cores for most of a minute, and a waiting one almost no
# processor time. The next run or up of any task, or the full run's speed stage before it measures (expire), shuts it down once it
# has waited $idle_limit seconds, a run or up that finds no free place shuts down the longest-waiting one at once, and while a run
# waits in the Mac's line for processors or memory every waiting one is shut down (unused_simulators.sh).
# run and up also delete a task simulator that no run or up has used for $unused_limit seconds, though its task is open (delete_unused).
# At most two task simulators run at once on this Mac, for all tasks of all the apps that use this script together. run and up
# boot theirs only once fewer than two others run; until then they wait in one line, first come, first served, and name the
# simulators they wait for, or how many live runs are ahead, each time that changes (say_ahead). One that is stopped while it waits, as by
# a time limit, takes its place back when a run or up for the same simulator comes within $kept_limit seconds; nobody waits for it meanwhile (keep_place).
# While a command of another task waits in that line, a task keeps one place: its next run joins the end of the line though the last one
# left its simulator booted, and a command for a second simulator lets the others go first (one_place_per_task.sh). Else a task whose runs
# follow each other, or that uses two simulators, holds both places for hours. With no other task waiting a task may use both.
# A simulator up booted is never taken as waiting: it keeps its place until down, or until a run finds its task closed.
# A simulator that does not boot, as on a Mac so loaded that launchd does not answer in time, is booted again up to $boot_tries
# times in all, and the command keeps its turn meanwhile (boot). Only the boot is repeated, never the program: it starts after the boot.
# run --processors --memory-mib takes the Mac's line for processors and memory only once a simulator place is there, and
# gives it back if another run took the place meanwhile, so no memory is held by a run that waits for a simulator. It keeps its
# place in the line for simulators until its own has booted, as every other run does, also when it has to wait again: a later run
# would otherwise take the free place each time this one turns to the Mac's line (keep_ticket).
# A run or up inside the Mac's line, put there by hand or started by a run that holds it, never waits: that line's memory is held until
# the command ends. It takes a place that is free, and is refused with exit 75 otherwise (refuse_in_macs_line).
# Each xcodebuild that run's program starts counts its UI tests against the change's limit, is refused when they go over it, and stops
# a hung test (ui_minutes.py); run refuses before it waits for a simulator when its program is that xcodebuild.
# run and up also set the checkout's builds to stay inside it (build_in_checkout.sh), so they go when the checkout goes.
# A simulator list that cannot be read stops every command with an error and changes nothing: under heavy load
# simctl can print a list that leaves out a simulator, and that must never read as "there is no such simulator". Only a
# command already waiting in the line keeps its place and reads the list again.
set -e

here=$(cd "$(dirname "$0")" && pwd)
root=$(cd "$here/../.." && pwd)
. "$here/ios_project.sh"
# shellcheck source=ios/Tools/one_place_per_task.sh disable=SC1091
. "$here/one_place_per_task.sh"
# shellcheck source=ios/Tools/unused_simulators.sh disable=SC1091
. "$here/unused_simulators.sh"
# shellcheck source=ios/Tools/slim_simulators.sh disable=SC1091
. "$here/slim_simulators.sh"
# Each booted simulator holds gigabytes of the Mac's memory.
most_running=2
# Seconds a simulator a run left booted waits before the next run or up of any task shuts it down.
idle_limit=600
# Seconds between two looks at the simulator list by the command first in the line.
eval "poll=\${${prefix}_SIM_POLL:-5}"
# How often a command boots its simulator before it gives up, and the seconds between two tries.
boot_tries=5
eval "boot_pause=\${${prefix}_SIM_BOOT_PAUSE:-30}"
eval "runtime_asked=\${${prefix}_SIM_RUNTIME:-}"
# Every app's copy of this script uses this one folder, or each app would have a limit of its own. It has the name of the app
# the script comes from because the copies in checkouts older than the shared limit use it too.
shared="$HOME/Library/Caches/praiselineup"
line="$shared/task-simulators"
# <id>.idle: a run left this simulator booted, at the file's time. <id>.up: up booted it, so it is not waiting.
# <id>.settled: this base simulator was made to the end. <process id>.bounced: the run that the Mac's line let in for that command
# found no simulator place, or its simulator in use. <process id>.waits: that command's run still waits in the Mac's line.
# <id>.run: locked while a run uses this simulator.
# Beside the line's folder, never in it: every file there that starts with a digit is a place in the line. Its second line names the
# task, and its third the simulator (note_ticket).
state="$shared/booted-simulators"
# The prefix of each app that ran or booted a simulator with this script on this Mac, one a line. A name alone does not say
# that a simulator is one of these: another tool's <word>-<8 hex digits> would take a place it never gives back.
apps="$shared/simulator-apps"

new=""
holder=""
said=""
ticket=""
booted=""
processors=""
memory=""
placed=""
keeper=""
freer=""
# shellcheck source=ios/Tools/simulator_line.sh disable=SC1091
. "$here/simulator_line.sh"

usage() {
  cat >&2 <<'EOF'
usage: task_simulator.sh run [--task <id>] [--device <type>] [--second] [--stock] [--no-udid] [--processors <n> --memory-mib <n>] -- <program> [arguments]
       task_simulator.sh up|down|delete [--task <id>] [--device <type>] [--second] [--stock]
       task_simulator.sh sweep | expire | list
       task_simulator.sh runtime [--device <type>] [--ios <version>]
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

# Fails when the device set holds a simulator named $1, which the list just read did not show: the list was not read in full.
listed_in_full() {
  record=$(record_named "$1")
  [ -z "$record" ] && return 0
  echo "could not read the simulator list in full: it left out $1, which the device set holds ($record); nothing was changed, try again" >&2
  return 1
}

# Reads the list and sets $udid to the id of the simulator named $name, or to nothing when there is none. Fails, as
# read_list does, also when the list left out a simulator of that name that the device set holds: then the list was not
# read in full, and acting on it would leave that simulator booted, or make a second one with the same name.
find_named() {
  read_list || return 1
  udid=$(udid_named "$name")
  [ -n "$udid" ] || listed_in_full "$name"
}

# Succeeds when a build or test is running on the simulator with id $1: an xcodebuild, xctest or UI test runner program
# whose command line names it, or the holder of a task_simulator.sh run or booting up on it. ps's comm is the program's own name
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

# Held for a moment, around every change of which simulators are waiting and every claim of one, so a run never claims a
# simulator another is shutting down. A run's place in the line is numbered under it too.
lock() {
  mkdir -p "$line" "$state"
  exec 9>> "$line/lock"
  lockf -s 9
}

unlock() {
  exec 9>&-
}

# Adds this app to those whose simulators count, before its first one boots.
join_apps() {
  lock
  grep -qxF -- "$prefix" "$apps" 2> /dev/null || echo "$prefix" >> "$apps"
  unlock
}

# Prints a pattern for the names of the task simulators of this app and of every other one that uses this script here, up to
# the space after the task id.
task_names() {
  prefixes=$({ echo "$prefix"; cat "$apps" 2> /dev/null; } | grep -xE '[A-Za-z][A-Za-z0-9]*' | paste -s -d '|' -)
  echo "($prefixes)-[0-9a-f]{8} "
}

# Prints the ids of the simulators runs left booted, the longest-waiting first, whichever app they are of.
waiting_ids() {
  [ -d "$state" ] || return 0
  # ls, because a glob cannot order by the time a record was written; the names are simulator ids, which ls prints as they are.
  # shellcheck disable=SC2012
  ls -tr "$state" | sed -n 's/\.idle$//p'
}

# Succeeds when the simulator with id $1, which a run left booted, runs in $list with no build or test on it.
is_waiting() {
  [ "$(state_of "$1")" = Booted ] && ! in_use "$1"
}

# Shuts down the waiting simulator with id $1. Call it under lock, with $list read since. Fails when a build or test uses
# it or it does not run, and forgets one that was shut down some other way.
shut_down_waiting() {
  if [ "$(state_of "$1")" = Shutdown ]; then
    rm -f "${state:?}/${1:?}.idle"
    return 1
  fi
  is_waiting "$1" && shut_down "$1" && rm -f "${state:?}/${1:?}.idle"
}

# Shuts down every simulator that has waited $idle_limit seconds, this command's own aside, which it is about to use.
expire_waiting() {
  lock
  if find_named 2> /dev/null; then
    for waited in $(waiting_ids); do
      [ "$waited" != "$udid" ] || continue
      ended=$(/usr/bin/stat -f %m "$state/$waited.idle" 2> /dev/null) || continue
      [ $(($(date +%s) - ended)) -ge "$idle_limit" ] || continue
      if shut_down_waiting "$waited"; then
        echo "shut down $waited, which had waited $((idle_limit / 60)) minutes" >&2
      fi
    done
  fi
  unlock
}

# Makes room by shutting down the longest-waiting simulator, and fails when none waits. With --processors the run makes
# room only once the Mac's line let it start, so before that this only says whether there is one.
make_room() {
  lock
  made=1
  if find_named 2> /dev/null; then
    for waited in $(waiting_ids); do
      if [ -n "$processors" ]; then
        is_waiting "$waited" || continue
      elif shut_down_waiting "$waited"; then
        echo "shut down $waited, which waited for a run, to make room" >&2
      else
        continue
      fi
      made=0
      break
    done
  fi
  unlock
  return "$made"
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
# the Mac, never assumed: one Mac can lack iOS 27.0, and only the iPhone Duo's own runtimes make an iPhone Duo. With $ios set,
# only a runtime of that version counts, by its major and minor numbers, as ShotRun.swift compares them. Call it
# directly, never inside $( ), so that a runtime list that cannot be read ends the script.
pick_runtime() {
  runtime=$runtime_asked
  [ -z "$runtime" ] || return 0
  runtimes=$(xcrun simctl list -j runtimes available)
  runtime=$(printf '%s\n' "$runtimes" | python3 -I -c '
import json, sys
def version(text):
    return tuple(int(part) for part in text.split("."))
device_type, lowest, ios = sys.argv[1], version(sys.argv[2]), sys.argv[3]
fits = [r for r in json.load(sys.stdin)["runtimes"]
        if version(r["version"]) >= lowest and any(t["identifier"] == device_type for t in r["supportedDeviceTypes"])
        and (not ios or version(r["version"])[:2] == version(ios)[:2])]
if fits:
    print(min(fits, key=lambda r: version(r["version"]))["identifier"])
' "$type_id" "$lowest_ios" "$ios")
}

# Shuts down the simulator with id $2 of a closed task of app $1, and deletes it when that is this app. Fails when a build or
# test run is using it.
free_closed() {
  shut_down "$2" 2> /dev/null || return 1
  [ "$1" != "$prefix" ] || xcrun simctl delete "$2" || return 1
  rm -f "${state:?}/${2:?}.idle" "${state:?}/${2:?}.up" "${state:?}/${2:?}.run"
}

# Deletes the simulators of closed tasks: a PL-<8 hex digits> simulator whose task has no working copy in any of
# Infinitary's worktrees folders on this Mac, and that no build or test run is using. One of another app that uses this
# script is only shut down, which gives up its place; that app's next run deletes it. Changes nothing when none of the
# folders exists, as then a missing working copy says nothing about the task. Other names are never touched.
prune_closed_tasks() {
  base="$HOME/Library/Application Support/infinitary"
  [ -d "$base/worktrees" ] || [ -d "$base/work/worktrees" ] || [ -d "$base/window-profile/worktrees" ] || return 0
  printf '%s\n' "$list" | awk -v names="^    $(task_names)" '
    $0 ~ names && match($0, / \([0-9A-F]+-[0-9A-F]+-[0-9A-F]+-[0-9A-F]+-[0-9A-F]+\)/) {
      split($1, name, "-"); print name[1], name[2], substr($0, RSTART + 2, RLENGTH - 3) }' | while read -r app id old; do
    [ "$id" != "$task" ] || continue
    [ ! -d "$base/worktrees/$id" ] || continue
    [ ! -d "$base/work/worktrees/$id" ] || continue
    [ ! -d "$base/window-profile/worktrees/$id" ] || continue
    [ "$app" = "$prefix" ] || [ "$(state_of "$old")" = Booted ] || continue
    # Under the lock, so a run whose task has no working copy here, as in a project that names tasks some other way, does not
    # claim the simulator meanwhile.
    lock
    if free_closed "$app" "$old"; then
      if [ "$app" = "$prefix" ]; then
        echo "deleted the simulator of closed task $id" >&2
      else
        echo "shut down the simulator of closed task $id of another app ($app)" >&2
      fi
    fi
    unlock
  done
}

# Deletes the simulator with id $1 when this command made it: it was never set up for tests, and the next command would take it for
# one that was.
discard_new() {
  [ -n "$new" ] || return 0
  xcrun simctl shutdown "$1" 2> /dev/null || true
  xcrun simctl delete "$1" && udid=""
}

# Boots the simulator with id $1, named $2, and boots it again after a pause when that fails, keeping this command's turn, its
# simulator and its memory. After $boot_tries tries it ends the command with simctl's status. simctl also fails on a simulator that is
# booted already, as when a person opened it in the Simulator app meanwhile: that one needs no other try.
boot() {
  tries=1
  while :; do
    failure=0
    xcrun simctl boot "$1" || failure=$?
    [ "$failure" -ne 0 ] || return 0
    ! read_list 2> /dev/null || [ "$(state_of "$1")" != Booted ] || return 0
    if [ "$tries" -ge "$boot_tries" ]; then
      echo "$2 did not boot in $boot_tries tries, so nothing was started on it" >&2
      discard_new "$1"
      leave_line
      exit "$failure"
    fi
    echo "$2 did not boot (try $tries of $boot_tries): keeping its turn and booting it again in $boot_pause seconds" >&2
    # Not on the ticket's descriptor: were this command killed, the sleep would keep its turn.
    sleep "$boot_pause" 8>&-
    tries=$((tries + 1))
  done
}

# Sets $base_udid to the base simulator of $device on $runtime, making it when there is none. The command that makes it
# is at the front of the line, so no two make one.
ensure_base() {
  base="$prefix-base ${runtime##*.} $device"
  base_udid=$(udid_named "$base")
  if [ -n "$base_udid" ]; then
    [ ! -e "$state/$base_udid.settled" ] || return 0
    # Its making was stopped part way.
    xcrun simctl shutdown "$base_udid" 2> /dev/null || true
    xcrun simctl delete "$base_udid"
  else
    listed_in_full "$base" || exit 1
  fi
  echo "making $base, once on this Mac: new simulators are copies of it" >&2
  base_udid=$(xcrun simctl create "$base" "$type_id" "$runtime")
  boot "$base_udid" "$base"
  # A first boot goes on working after bootstatus says it booted, for minutes on a busy Mac: wait for its processes.
  python3 -I "$here/settle_simulator.py" "$base_udid" >&2
  xcrun simctl shutdown "$base_udid"
  mkdir -p "$state"
  : > "$state/$base_udid.settled"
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
  ensure_base
  udid=$(xcrun simctl clone "$base_udid" "$name")
  new=1
  echo "created $name on $runtime" >&2
}

# Prints the name of each task simulator that is running, of any app that uses this script, the one named $name aside: those
# $list shows, and those it left out whose record in the device set says they run (state 1 is shut down, 0 being made).
others_running() {
  names=$(task_names)
  printf '%s\n' "$list" |
    sed -nE "s/^    ($names.*) \([0-9A-F-]{36}\) \((Booted|Booting|Shutting Down)\).*/\1/p" | grep -vxF -- "$name" || true
  for plist in "$HOME"/Library/Developer/CoreSimulator/Devices/*/device.plist; do
    [ -f "$plist" ] || continue
    id=${plist%/device.plist}
    case $list in *"(${id##*/})"*) continue ;; esac
    other=$(plutil -extract name raw -o - "$plist" 2> /dev/null || true)
    printf '%s\n' "$other" | grep -qE "^$names" && [ "$other" != "$name" ] || continue
    [ "$(plutil -extract isDeleted raw -o - "$plist" 2> /dev/null)" != true ] || continue
    case $(plutil -extract state raw -o - "$plist" 2> /dev/null) in 2 | 3 | 4) echo "$other" ;; esac
  done
}

# Prints $1 once, not at every look, while the command waits in the line. Every wait says so here first, so a command that must not wait
# ends here.
say_waiting() {
  refuse_in_macs_line "$1"
  [ "$1" = "$said" ] || echo "waiting in line: $1" >&2
  said=$1
}

leave_line() {
  [ -n "$ticket" ] || return 0
  if [ -n "$keeper" ]; then
    # Under lock, so the keeper never looks for a ticket that is gone, whose number the next command may have by then.
    lock
    rm -f "${line:?}/${ticket:?}"
    kill "$keeper" 2> /dev/null || true
    unlock
  else
    rm -f "${line:?}/${ticket:?}"
    exec 8>&-
  fi
  ticket=""
  keeper=""
}

# Hands the ticket to a process of its own, the keeper, before this command turns to the Mac's line, so the run stays at the front
# meanwhile. This command cannot let go of a lock while it waits for the run in that line, and descriptor 8 passed on to that run
# would be held by the line's own programs until the run ends.
# The ticket's file names the command it is for: "<id> in-macs-line" while this one stands in the Mac's line, then the run that line
# let in (take_over), and this one again when that run found no place (give_back). The keeper lets go when that command ends,
# and the place is then kept like any stopped one's. It gives the place up while this one stands in the Mac's line and a command
# behind it holds memory there, or each could wait for the other for good: a run put inside that line by hand, of a copy of this script in
# an older checkout, which still waits there. Six looks give the Mac's line time to let this run in first.
keep_ticket() {
  if [ -z "$ticket" ] || [ -n "$keeper" ]; then
    return 0
  fi
  lock
  note_ticket "$$"
  unlock
  (
    looks=0
    while :; do
      sleep "$poll" 8>&-
      lock
      read -r id where < "$line/$ticket" || break
      kill -0 "$id" 2> /dev/null || break
      if [ -z "$where" ]; then
        looks=0
      else
        looks=$((looks + 1))
        if [ "$looks" -ge 6 ] && memory_held_in_line; then
          rm -f "${line:?}/${ticket:?}"
          break
        fi
      fi
      unlock
    done
  ) > /dev/null 2>&1 &
  keeper=$!
  exec 8>&-
}

# Succeeds when a command that waits in the line, of an older copy of this script, already holds processors and memory in the Mac's line.
memory_held_in_line() {
  for waiting in "$line"/[0-9]*; do
    read -r id where < "$waiting" || continue
    [ "$where" != holds-memory ] || ! kill -0 "$id" 2> /dev/null || return 0
  done
  return 1
}

# Writes $2 in the file of the kept ticket, which was for command $1, or forgets the ticket when the keeper has let go of it.
hand_ticket() {
  [ -n "$keeper" ] || return 0
  lock
  id=""
  if [ -e "$line/$ticket" ]; then
    read -r id where < "$line/$ticket" || true
  fi
  if [ "$id" = "$1" ]; then
    note_ticket "$2"
  else
    ticket=""
    keeper=""
  fi
  unlock
}

# Takes the ticket that the command which joined the Mac's line keeps for this run, so this one stands at the front instead.
take_over() {
  read -r ticket keeper waiter <<EOF
${task_simulator_ticket:-}
EOF
  unset task_simulator_ticket
  hand_ticket "$waiter" "$$"
}

# Ends a run the Mac's line let in that found no simulator place, or its simulator in use, so it gives its processors and memory
# back. The command that joined that line reads the file and waits again. $1 says why.
give_back() {
  hand_ticket "$$" "$waiter"
  # A ticket of this run's own would read as a stopped command's.
  [ -n "$keeper" ] || leave_line
  : > "$placed"
  echo "$1" >&2
  exit 75
}

# Succeeds when this command shares the simulator with a run on it: an up, or a run started inside that run.
shares_simulator() {
  [ "$cmd" = up ] || case " ${task_simulator_inside:-} " in *" $udid "*) ;; *) return 1 ;; esac
}

# Locks the simulator for this run on descriptor 7, which hold passes on to the holder. Fails when another run has it. Call it
# under lock.
take_simulator() {
  ! shares_simulator || return 0
  exec 7>> "$state/$udid.run"
  lockf -s -t 0 7 || { exec 7>&-; return 1; }
}

# Waits while another run uses the simulator named $name, and fails when none does. It gives up its turn in the line for
# simulators, which others would wait behind until that run ends; take_place takes a new one if the simulator no longer runs then.
wait_for_other_run() {
  [ -n "$udid" ] && ! shares_simulator || return 1
  ! lockf -k -n -s -t 0 "$state/$udid.run" true && [ -e "$state/$udid.run" ] || return 1
  leave_line
  say_waiting "another run is using $name"
  lockf -k -n -s "$state/$udid.run" true || true
}

# Deletes closed tasks' simulators and unused ones, and shuts down those that waited too long, then returns once the simulator named $name
# may boot: it runs already ($booted is set then), or fewer than $most_running others do, or one of them is waiting. A simulator that
# runs already needs no turn in the line, unless it only waits and another task does too, or this run is to wait in the Mac's line: it may
# be shut down meanwhile, and without a turn the run would then go behind the commands that came after it. The
# command stays at the front of the line until leave_line, after its boot, so no two commands count the same free place.
take_place() {
  booted=""
  join_apps
  prune_closed_tasks
  delete_unused
  expire_waiting
  if [ -z "$ticket" ] && [ "$(state_of "$udid")" = Booted ] && { ! only_waits "$udid" || { [ -z "$processors" ] && ! another_task_waits; }; }; then
    booted=1
    return 0
  fi
  no_place="no simulator place is free any more: leaving the Mac's line to wait for one"
  [ -n "$ticket" ] || join_line || give_back "$no_place"
  while :; do
    # A run in the Mac's line was at the front, with a place in sight, when its command turned to that line.
    [ -n "$placed" ] || wait_for_turn
    if ! find_named 2> /dev/null; then
      [ -z "$placed" ] || give_back "$no_place"
      say_waiting "could not read the simulator list, reading it again"
    else
      running=$(others_running)
      free=""
      if place_there; then
        if one_is_enough; then
          let_others_go
          continue
        fi
        free=1
      fi
      if [ "$(state_of "$udid")" = Booted ]; then
        booted=1
        return 0
      fi
      [ "$(printf '%s\n' "$running" | grep -c .)" -ge "$most_running" ] || return 0
      # Not for a simulator that began to wait only since that look: its place may be another task's.
      if [ -n "$free" ] && make_room; then
        [ -z "$processors" ] || return 0
        continue
      fi
      [ -z "$placed" ] || give_back "$no_place"
      say_waiting "no run is ahead, but at most $most_running task simulators run at once on this Mac, and these are running: $(printf '%s\n' "$running" | paste -s -d , - | sed 's/,/, /g')"
      prune_closed_tasks
    fi
    sleep "$poll" 8>&-
  done
}

# Takes a place and claims the simulator for this command, returning under lock with $list read since: nothing shuts it
# down as waiting from here on.
claim() {
  while :; do
    take_place
    lock
    if find_named; then
      # Shut down between the look and the lock: it needs a place like any other.
      if [ -n "$booted" ] && [ "$(state_of "$udid")" != Booted ]; then
        unlock
        continue
      fi
      [ -n "$udid" ] || return 0
      ! take_simulator || break
      [ -z "$placed" ] || give_back "another run is using $name: leaving the Mac's line to wait for it"
      unlock
      wait_for_other_run || true
    else
      unlock
      sleep "$poll"
    fi
  done
  rm -f "${state:?}/${udid:?}.idle"
  # An up whose simulator was since shut down some other way, such as by a restart of the Mac.
  [ "$(state_of "$udid")" = Booted ] || rm -f "${state:?}/${udid:?}.up"
}

# Boots the simulator take_place let in, or creates it when $udid is empty, leaving its id in $udid.
boot_named() {
  [ -n "$udid" ] || create_named
  if [ -n "$new" ] || [ "$(state_of "$udid")" != Booted ]; then
    # At each boot and not only for a new simulator, so one made without a stored look gets it too.
    sh "$here/store_look.sh" "$udid"
    slim_down "$udid" "$name"
    boot "$udid" "$name"
  fi
  leave_line
  xcrun simctl bootstatus "$udid" -b > /dev/null
  if [ -n "$new" ]; then
    # A new simulator needs the pasteboard link closed and the keyboard kept on screen before the tests can run.
    sh "$here/close_pasteboard_link.sh" "$udid" >&2
    sh "$here/keep_keys_on_screen.sh" "$udid" >&2
  fi
}

# Marks the simulator as in use until release, or until this command ends: the holder ends by itself within a second if
# the command is killed. It lets go of descriptors 8 and 9, or it would keep the line, and of the output, or a $( ) around
# up would wait for it. It keeps descriptor 7, a run's lock on the simulator, and this command lets go of it, or what the program
# leaves running would keep it. A signal to the run's process group does not end the holder, as the program may take a while to end.
hold() {
  sh -c 'trap "" HUP INT TERM; while kill -0 "$1" 2> /dev/null; do sleep 1 7>&-; done' "task_simulator.sh run holds $udid" "$$" \
    > /dev/null 2>&1 8>&- 9>&- &
  holder=$!
  exec 7>&-
}

release() {
  [ -n "$holder" ] || return 0
  kill -KILL "$holder" 2> /dev/null || true
  wait "$holder" 2> /dev/null || true
  holder=""
}

# Takes the claimed simulator, making it first when there is none, holds it and boots it.
boot_held() {
  if [ -z "$udid" ]; then
    # Nothing can claim a simulator that is not there, and making one takes minutes that others must not wait for.
    unlock
    create_named
    take_simulator
  fi
  hold
  unlock
  boot_named
}

cmd_up() {
  find_named
  sh "$here/build_in_checkout.sh"
  claim
  [ -z "$udid" ] || : > "$state/$udid.up"
  # Held while it boots, so a down meanwhile cannot free its place and have it boot again without one.
  trap release EXIT
  trap 'exit 129' HUP
  trap 'exit 130' INT
  trap 'exit 143' TERM
  boot_held
  # Again: a down, refused while this held it, may have taken the mark, and a run that ended then left it waiting.
  lock
  rm -f "${state:?}/${udid:?}.idle"
  : > "$state/$udid.up"
  unlock
  echo "$udid"
}

# Records when run left the simulator booted, once its program has ended or a signal stopped it, unless up booted it.
finish_run() {
  # Under lock, or the next run could claim the simulator before this one records it as waiting.
  lock
  release
  [ -n "$udid" ] || return 0
  [ -e "$state/$udid.up" ] || touch "$state/$udid.idle"
  unlock
}

# run --processors --memory-mib: waits for a simulator place, then in the Mac's line, where the same run takes the place.
# xcodebuild hands each TEST_RUNNER_ variable to the tests without that prefix, so a unit test that spreads work over the cores keeps
# within the processors declared here (BoundedParallel in PraiseLineupTests/Support).
run_in_line() {
  find_named
  mkdir -p "$state"
  # A name of this command's own, as two runs for one simulator can stand in the Mac's line at once, and one would remove what the
  # other has yet to read. It goes to the run in the environment, so that line's command stays the same for a given simulator and
  # can rejoin its place after a restart.
  bounced="$state/$$.bounced"
  waits="$state/$$.waits"
  while :; do
    take_place
    ! wait_for_other_run || continue
    keep_ticket
    hand_ticket "$$" "$$ in-macs-line"
    rm -f "${bounced:?}"
    free_memory_meanwhile "$waits"
    status=0
    task_simulator_ticket="${keeper:+$ticket $keeper $$}" task_simulator_bounced="$bounced" TEST_RUNNER_PL_TEST_PROCESSORS="$processors" \
      infinitary-load-axi run --processors "$processors" --memory-mib "$memory" -- \
      sh "$here/task_simulator.sh" run --task "$task" --device "$device" $second $stock --placed -- "$@" || status=$?
    stop_freeing "$waits"
    [ -e "$bounced" ] || exit "$status"
    rm -f "${bounced:?}"
    # Forgets a ticket the keeper let go of meanwhile, so take_place joins the line again.
    hand_ticket "$$" "$$"
  done
}

cmd_run() {
  # Refused before any wait where the program's own arguments already say its UI tests go over. A copy of this script in another
  # project may come without ui_minutes.py, and then nothing is counted.
  if [ -e "$here/ui_minutes.py" ] && [ -z "$placed" ]; then
    python3 -I "$here/ui_minutes.py" check --device "$device" -- "$@" || exit $?
  fi
  if [ -n "$processors" ]; then
    run_in_line "$@"
  fi
  # The Mac's line let this run in, so its command frees no more memory for it.
  [ -z "$placed" ] || rm -f "${placed%.bounced}.waits"
  find_named
  sh "$here/build_in_checkout.sh"
  [ -z "$placed" ] || take_over
  # Before the traps: a run stopped while it waits has no simulator to record.
  claim
  trap finish_run EXIT
  trap 'exit 129' HUP
  trap 'exit 130' INT
  trap 'exit 143' TERM
  # Held from before its boot until the run ends, steps between programs included.
  boot_held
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
  # For a run the program starts on this simulator.
  export task_simulator_inside="${task_simulator_inside:-} $udid"
  if [ -e "$here/ui_minutes.py" ]; then
    export task_simulator_device="$device" PATH="$here/limited:$PATH"
  fi
  status=0
  "$@" || status=$?
  exit "$status"
}

cmd_expire() {
  udid=""
  expire_waiting
}

cmd_down() {
  lock
  find_named
  if [ -z "$udid" ]; then
    echo "no simulator named $name" >&2
    return 0
  fi
  # Before the shutdown, which a run on the simulator refuses: that run then leaves it waiting like any other.
  rm -f "${state:?}/${udid:?}.up"
  shut_down "$udid"
  rm -f "${state:?}/${udid:?}.idle"
  echo "shut down $name" >&2
}

cmd_delete() {
  lock
  find_named
  if [ -z "$udid" ]; then
    echo "no simulator named $name" >&2
    return 0
  fi
  shut_down "$udid"
  xcrun simctl delete "$udid"
  rm -f "${state:?}/${udid:?}.idle" "${state:?}/${udid:?}.up" "${state:?}/${udid:?}.run"
  echo "deleted $name" >&2
}

cmd_sweep() {
  lock
  read_list
  # A base simulator is booted only while it is made, unless that was stopped part way.
  printf '%s\n' "$list" | grep -E "^    $prefix-([0-9a-f]{8}|base) .*\(Booted\)" | while read -r line; do
    udid=$(printf '%s\n' "$line" | sed 's/.*(\([0-9A-F-]*\)) (Booted).*/\1/')
    if shut_down "$udid"; then
      rm -f "${state:?}/${udid:?}.idle" "${state:?}/${udid:?}.up"
      echo "shut down $udid" >&2
    fi
  done
}

# Prints the runtime a new simulator of $device would get, for make_gate_simulator.sh, so the gate's base simulator and the tasks'
# own use one pick and one lowest iOS; with --ios, the runtime of that version, for pictures_runtime.sh.
cmd_runtime() {
  type_id=$(device_type_id)
  # No device type means simctl did not answer: asked for a version, nothing printed would read as "not installed".
  [ -n "$type_id" ] || { [ -z "$ios" ]; return; }
  runtime_asked=""
  pick_runtime
  [ -z "$runtime" ] || echo "$runtime"
}

cmd_list() {
  read_list
  printf '%s\n' "$list" | grep -E "^    $prefix-" || true
}

[ $# -gt 0 ] || usage
cmd=$1
shift
case $cmd in
  run | up | down | delete | sweep | expire | list | runtime) ;;
  *) usage ;;
esac

task=""
device=iphone
second=""
stock=""
no_udid=""
program=""
ios=""
while [ $# -gt 0 ]; do
  case $1 in
    --task) task=$2; shift 2 ;;
    --device) device=$2; shift 2 ;;
    --second) second=--second; shift ;;
    --stock) stock=--stock; shift ;;
    --no-udid) [ "$cmd" = run ] || usage; no_udid=1; shift ;;
    --ios) [ "$cmd" = runtime ] && [ -n "${2:-}" ] || usage; ios=$2; shift 2 ;;
    --processors) [ "$cmd" = run ] || usage; processors=$2; shift 2 ;;
    --memory-mib) [ "$cmd" = run ] || usage; memory=$2; shift 2 ;;
    # From run_in_line only: the run is inside the Mac's line, and the file $placed says it found no place there.
    --placed) [ "$cmd" = run ] || usage; placed=${task_simulator_bounced:?}; unset task_simulator_bounced; shift ;;
    --) [ "$cmd" = run ] || usage; program=1; shift; break ;;
    *) usage ;;
  esac
done
case $device in
  iphone) device=$iphone ;;
  ipad) device=$ipad ;;
esac
if [ "$cmd" = run ] && { [ -z "$program" ] || [ $# -eq 0 ]; }; then
  usage
fi
# A run can wait for hours, and its program would only then find that the shell dropped the id (issue #1587). With $placed set, the
# command that joined the Mac's line was asked this.
if [ "$cmd" = run ] && [ -z "$no_udid" ] && [ -z "$placed" ]; then
  case $* in
    *'{udid}'*) ;;
    *)
      cat >&2 <<'EOF'
refused: no argument of the program holds {udid}, so it would not get the simulator's id. Nothing was started.
Write it in quotes where the program takes the id, as '{udid}': zsh drops an unquoted {udid} before a redirect such as > log.
For a program that needs no id, put --no-udid before the --.
EOF
      exit 2
      ;;
  esac
fi
if { [ -n "$processors" ] && [ -z "$memory" ]; } || { [ -z "$processors" ] && [ -n "$memory" ]; }; then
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
  name="$prefix-$task $device${stock:+ stock}${second:+ 2}"
fi

case $cmd in
  run) cmd_run "$@" ;;
  up) cmd_up ;;
  down) cmd_down ;;
  delete) cmd_delete ;;
  sweep) cmd_sweep ;;
  expire) cmd_expire ;;
  list) cmd_list ;;
  runtime) cmd_runtime ;;
esac
