#!/bin/sh
# Replays R15's broken order and its neighbours on the shipped ios/Tools/task_simulator.sh: a simulator of each app runs and a third
# run comes, from either app, with sizes or without, with a free place, one that waits or one the list leaves out, and after boots that
# fail. Only simctl, ps, xcodebuild and the Mac's line are stand-ins. The tests count the running simulators after every boot.
set -eu
cd "$(dirname "$0")/../../ios/Tools"
work=$(mktemp -d "${TMPDIR:-/tmp}/r15.XXXXXX")
trap 'rm -rf "$work"' EXIT

# Each mostly waits for its commands, so they run at once.
while read -r file test; do
  python3 "$file.py" "$test" >"$work/$test" 2>&1 </dev/null || echo "$test" >>"$work/failed" &
done <<'TESTS'
test_booted_simulators TwoApps.test_a_run_waits_while_two_of_any_app_run_and_takes_the_place_of_the_one_that_ends
test_booted_simulators TwoApps.test_runs_of_two_apps_wait_in_one_line
test_booted_simulators TwoApps.test_a_run_makes_room_with_another_apps_waiting_simulator_and_never_with_one_in_use
test_booted_simulators TwoApps.test_another_apps_running_simulator_the_list_left_out_keeps_its_place
test_task_simulator TwoAtOnce.test_runs_in_the_line_start_one_at_a_time_in_the_order_they_came
test_task_simulator TwoAtOnce.test_a_run_with_sizes_that_finds_its_place_taken_stays_ahead_of_later_runs
test_task_simulator FailedBoot.test_a_run_whose_simulator_does_not_boot_keeps_its_turn_and_boots_again
test_task_simulator FailedBoot.test_a_run_gives_up_after_five_boots_and_the_next_in_the_line_goes
TESTS
wait
[ -e "$work/failed" ] || { echo "8 orders keep R15 on the shipped script"; exit 0; }
while read -r test; do cat "$work/$test"; done <"$work/failed"
# scripts/proofs.sh shows the last line alone.
echo "R15 or an order it rests on broke in $(paste -s -d ' ' "$work/failed")"
exit 1
