# shellcheck shell=sh disable=SC2154
# While a command of another task waits for a simulator, a task keeps one place: the part of task_simulator.sh, which reads this file, that
# decides it. The variables and the functions not defined here are that script's.

# Succeeds when a command of another task waits in the line. A ticket no command holds is a stopped one's, and one that names no task is
# from an older copy of this script, in another task's checkout.
another_task_waits() {
  others=1
  lock
  for waiting in "$line"/[0-9]*; do
    [ -e "$waiting" ] && [ "$waiting" != "$line/$ticket" ] || continue
    [ "$(sed -n 2p "$waiting")" != "$task" ] || continue
    ! lockf -k -n -s -t 0 "$waiting" true || continue
    others=0
    break
  done
  unlock
  return "$others"
}

# Succeeds when the simulator with id $1 runs only because a run left it booted, so that it gives its place to whoever needs one.
only_waits() {
  [ -e "$state/$1.idle" ] && is_waiting "$1"
}

# Succeeds when this task has another simulator than $name in $list that keeps its place: a run uses it, or up booted it.
has_another() {
  while read -r other; do
    [ -n "$other" ] || continue
    only_waits "$(udid_named "$other")" || return 0
  done <<EOF
$(others_running | grep -E "^[A-Za-z0-9]+-$task ")
EOF
  return 1
}

# Succeeds when this command could take a place now: fewer than $most_running of $running run, one of them or its own only waits. Its own
# simulator in use, or booted by up, has its place already.
place_there() {
  if [ "$(state_of "$udid")" = Booted ]; then
    only_waits "$udid"
    return
  fi
  [ "$(printf '%s\n' "$running" | grep -c .)" -ge "$most_running" ] || return 0
  for waited in $(waiting_ids); do
    ! is_waiting "$waited" || return 0
  done
  return 1
}

# Succeeds when a place that is there is for another task: this one has a simulator, and another task waits. Ask it only once
# place_there: then no other task has a simulator that keeps its place, so the next command of another task takes it, and no two
# commands go on letting each other pass.
one_is_enough() {
  has_another && another_task_waits
}

# Ends a command that is about to wait, as $1 says, inside the Mac's line, where it was put by hand or by the run that started it: that
# line's processors and memory stay taken until this command ends. A run that line let in itself (--placed) gives them back instead
# (give_back).
refuse_in_macs_line() {
  [ -n "${INFINITARY_LOAD_HOLD:-}" ] && [ -z "$placed" ] || return 0
  leave_line
  cat >&2 <<EOF
refused to wait inside the Mac's line: $1. Nothing was started on $name.
The processors and memory this command was started with would stay taken while it waits.
Start it again outside infinitary-load-axi run and outside any other run: task_simulator.sh run --processors <n> --memory-mib <n> -- <program>
waits for its simulator first and only then in that line. A second simulator of the task takes --second too.
EOF
  exit 75
}

# Goes from the front of the line to its end. A run the Mac's line let in gives its memory back first, and the command that joined that
# line comes here in its turn.
let_others_go() {
  [ -z "$placed" ] || give_back "another task waits for a simulator, and this task has one: leaving the Mac's line to let it go first"
  leave_line
  say_waiting "another task waits for a simulator, and this task has one"
  join_line
}
