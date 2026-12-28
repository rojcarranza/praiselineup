# shellcheck shell=sh disable=SC2154
# What happens to simulators nothing uses: the part of task_simulator.sh, which reads this file, that gives their memory to runs that wait
# in the Mac's line, and their disk space back after a day. The variables and the functions not defined here are that script's.

# Seconds without a run or an up after which a task's simulator is deleted, though its task is still open.
unused_limit=86400

# Shuts down every simulator that only waits. Fails when the list cannot be read; the caller looks again.
shut_down_all_waiting() {
  lock
  if read_list 2> /dev/null; then
    for waited in $(waiting_ids); do
      if shut_down_waiting "$waited"; then
        echo "shut down $waited, which waited for a run, to give its memory to the runs in the Mac's line" >&2
      fi
    done
  fi
  unlock
}

# Starts a process of its own that shuts down the simulators that only wait, this run's own too, for as long as the Mac's line keeps this
# run waiting: until the run that line let in removes the file $1, or this command ends. Its first six looks do nothing, as a boot costs
# more than a short wait. A simulator booted by up, or that a run uses, is never one that only waits.
free_memory_meanwhile() {
  : > "$1"
  (
    looks=0
    # Not on this command's output, or whoever reads that would wait for the sleep when this command is killed.
    while sleep "$poll" > /dev/null 2>&1; kill -0 "$$" 2> /dev/null && [ -e "$1" ]; do
      looks=$((looks + 1))
      [ "$looks" -ge 6 ] && [ -n "$(waiting_ids)" ] || continue
      shut_down_all_waiting
    done
    rm -f "${1:?}"
  ) &
  freer=$!
}

# Ends that process, once the Mac's line is done with this command's run.
stop_freeing() {
  rm -f "${1:?}"
  kill "$freer" 2> /dev/null || true
}

# Succeeds when no run and no up has used the simulator with id $1 for $unused_limit seconds. CoreSimulator writes a simulator's record when
# it is made, boots and shuts down, whichever copy of this script did it. One that is booted counts only when a run left it so; one up
# booted, or in any other state, such as booting, is in use.
is_unused() {
  case $list in
    *"($1) (Shutdown)"*) used="$HOME/Library/Developer/CoreSimulator/Devices/$1/device.plist" ;;
    *"($1) (Booted)"*) used="$state/$1.idle" ;;
    *) return 1 ;;
  esac
  used=$(/usr/bin/stat -f %m "$used" 2> /dev/null) || return 1
  [ $(($(date +%s) - used)) -ge "$unused_limit" ] && ! in_use "$1"
}

# Deletes this app's task simulators that nothing has used for $unused_limit seconds, the one named $name aside, which this command is
# about to use. The next run of such a one's task makes a new one from the base. Other names, such as the bases and PL-gate, are never touched.
delete_unused() {
  printf '%s\n' "$list" | sed -nE "s/^    ($prefix-[0-9a-f]{8} .*) \(([0-9A-F-]{36})\) \([A-Za-z ]*\).*/\2 \1/p" | while read -r old named; do
    [ "$named" != "$name" ] && is_unused "$old" || continue
    # Again under the lock, as a run may have claimed it since that list was read.
    lock
    if read_list 2> /dev/null && is_unused "$old" && free_closed "$prefix" "$old"; then
      echo "deleted $named, which nothing had used for $((unused_limit / 3600)) hours: its task's next run makes a new one" >&2
    fi
    unlock
  done
}
