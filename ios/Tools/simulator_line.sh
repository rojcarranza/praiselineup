# shellcheck shell=sh disable=SC2154
# The places in the line of the commands that wait for a simulator. Part of task_simulator.sh, which reads this file and sets the
# variables and functions not defined here.

# Seconds a stopped command's place in the line is kept for its next run, from when a command behind it saw that it was stopped.
kept_limit=3600
# The number of the ticket whose command is at the front of the line, or was when it ended.
front="$line/front"

# Prints the numbers of the tickets in the line, the first to have come first.
tickets() {
  find "$line" -name '[0-9]*' -exec basename {} \; | sort -n
}

# Succeeds when a command holds ticket $1.
is_held() {
  ! lockf -k -n -s -t 0 "$line/$1" true && [ -e "$line/$1" ]
}

# Writes $1 as the first line of this command's ticket, whose second names the task and whose third the simulator, which its next run
# looks for if this command is stopped. The copies of this script in older checkouts share the line and read the first line alone.
# Call it under lock, as another_task_waits reads it under lock.
note_ticket() {
  printf '%s\n%s\n%s\n' "$1" "$task" "$name" > "$line/$ticket"
}

# Marks ticket $1, which no command holds any more, as kept for the next run on its simulator. Deletes one marked $kept_limit
# seconds ago, and one that names no simulator, as an older copy's. Call it under lock.
keep_place() {
  [ -e "$line/$1" ] || return 0
  owner=$(sed 1d "$line/$1")
  if [ -z "$(sed -n 3p "$line/$1")" ]; then
    rm -f "${line:?}/${1:?}"
  elif [ "$(sed -n 1p "$line/$1")" != stopped ]; then
    printf 'stopped\n%s\n' "$owner" > "$line/$1"
  elif [ $(($(date +%s) - $(/usr/bin/stat -f %m "$line/$1"))) -ge "$kept_limit" ]; then
    rm -f "${line:?}/${1:?}"
  fi
}

# Takes the ticket that a stopped command for this simulator left, and fails when there is none. Call it under lock.
take_kept_place() {
  for ticket in $(tickets); do
    [ "$(sed -n 3p "$line/$ticket" 2> /dev/null)" = "$name" ] || continue
    if ! kill -0 "$(sed 's/ .*//;1q' "$line/$ticket")" 2> /dev/null; then
      # The command ended, but its keeper sees that only at its next look, and a boot it started may still go on.
      unlock
      lockf -k -n -s -t 30 "$line/$ticket" true || true
      lock
    fi
    is_held "$ticket" || keep_place "$ticket"
    [ "$(sed -n 3p "$line/$ticket" 2> /dev/null)" = "$name" ] || continue
    exec 8>> "$line/$ticket"
    ! lockf -s -t 0 8 || return 0
    exec 8>&-
  done
  ticket=""
  return 1
}

# Joins the end of the line, or takes back the place that a stopped command for this simulator had. Each command in the line has a
# numbered ticket file, locked on descriptor 8 until leave_line. The Mac lets a lock go when its holder ends, however it ends, so a
# stopped command never blocks the line; what a command waits with must not have the descriptor, as it can outlive the command.
# One lock that all wait for would not do: lockf lets its waiters in out of order. A run the Mac's line let in without a ticket fails
# when a command is ahead, as that one may be waiting for the memory this run holds; the command that joined the Mac's line then
# waits here instead.
join_line() {
  lock
  if [ -z "$placed" ] && take_kept_place; then
    echo "taking back the place in the line that a stopped command kept" >&2
  else
    ticket=$(($(tickets | tail -n 1) + 1))
    exec 8>> "$line/$ticket"
    lockf -s 8
  fi
  if [ -n "${INFINITARY_LOAD_HOLD:-}" ] && [ -z "$placed" ]; then
    note_ticket "$$ holds-memory"
  else
    note_ticket "$$"
  fi
  # An earlier command with this number may have ended at the front.
  [ "$(cat "$front" 2> /dev/null)" != "$ticket" ] || rm -f "$front"
  unlock
  if [ -n "$placed" ] && ! at_front; then
    leave_line
    return 1
  fi
}

# Succeeds when no command waits ahead of this one and no other is at the front, and puts this one there. Else it leaves in $ahead
# the ticket to wait for: the nearest one ahead, or the one at the front. Only the command at the front gives that up, here or by
# leaving the line, so one that takes its place back never counts the same free simulator place as one that moved up meanwhile.
at_front() {
  lock
  ahead=""
  for number in $(tickets | sort -rn); do
    [ "$number" -lt "$ticket" ] || continue
    if is_held "$number"; then
      ahead=$number
      break
    fi
    keep_place "$number"
  done
  turn=$(cat "$front" 2> /dev/null) || turn=""
  if [ -n "$ahead" ]; then
    [ "$turn" != "$ticket" ] || rm -f "$front"
  elif [ -n "$turn" ] && [ "$turn" != "$ticket" ] && is_held "$turn"; then
    ahead=$turn
  else
    echo "$ticket" > "$front"
  fi
  unlock
  [ -z "$ahead" ]
}

# Says how many live runs this command waits for, when that changed: those that came before it, and the one at the front when this one
# took its place back ahead of that. A stopped command's ticket says so in place of its process, which sh's own kill -0 would take for one
# that runs; an ended command's names a process that is gone.
say_ahead() {
  count=0
  lock
  for waiting in "$line"/[0-9]*; do
    number=${waiting##*/}
    [ "$number" -lt "$ticket" ] || [ "$number" = "$ahead" ] || continue
    read -r id where < "$waiting" || continue
    if [ "$id" != stopped ] && kill -0 "$id" 2> /dev/null; then
      count=$((count + 1))
    fi
  done
  unlock
  # The one to wait for may have ended since at_front found it.
  if [ "$count" -le 1 ]; then
    say_waiting "1 run is ahead"
  else
    say_waiting "$count runs are ahead"
  fi
}

# Returns once this command is at the front of the line.
wait_for_turn() {
  # lockf takes whole seconds.
  look=${poll%.*}
  [ "${look:-0}" -ge 1 ] || look=1
  until at_front; do
    say_ahead
    if [ "$ahead" -lt "$ticket" ]; then
      # Goes on at once when the nearest one ahead ends, and counts again meanwhile, as another may end first.
      until lockf -k -n -s -t "$look" "$line/$ahead" true 8>&- || [ ! -e "$line/$ahead" ]; do
        say_ahead
      done
    else
      # That one may step back and keep its ticket.
      sleep "$poll" 8>&-
    fi
  done
}
