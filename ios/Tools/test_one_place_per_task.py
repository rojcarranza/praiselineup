#!/usr/bin/env python3
"""Tests for how ios/Tools/task_simulator.sh shares the two simulator places between tasks: while another task waits, a task keeps one
place and its next run joins the line.

Intent, the owner's pick after a day when ten tasks waited about 12 hours while one held both simulators: "one simulator for each task"
while others wait. With nobody waiting a task may still use both (test_task_simulator.py, a task's second simulator).

They run the script as test_task_simulator.py does, with its stand-ins. Run with: python3 ios/Tools/test_one_place_per_task.py
"""
import os
import time
import unittest

from test_task_simulator import (BUSY_ID, BUSY_UDID, LAST_ID, LAST_UDID, LINE_LIST, NAME, NEW_UDID, OPEN_ID, OPEN_UDID, TASK, UDID,
                                 LineOfRuns)


class OnePlaceEach(LineOfRuns):
    HAS_ONE = "waiting in line: another task waits for a simulator, and this task has one\n"
    AHEAD = "waiting in line: 1 run is ahead\n"

    def setUp(self):
        super().setUp()
        self.reads(LINE_LIST + f"    {NAME} 2 ({NEW_UDID}) (Shutdown)\n")
        self.gate = os.path.join(self.tmp.name, "let-in")

    def starts(self, task, *options):
        run = self.start("run", task, *options, *self.PROGRAM)
        self.assertEqual(run.stdout.readline(), "started\n", options)
        return run

    def in_the_macs_line(self, task, *options):
        """A sized run that stands in the Mac's line until let_in."""
        asked = self.changes().count("line ")
        self.env["PL_LINE_UNTIL"] = self.gate
        run = self.start("run", task, *options, *self.SIZES, *self.PROGRAM)
        del self.env["PL_LINE_UNTIL"]
        while self.changes().count("line ") == asked:
            self.assertIsNone(run.poll())
            time.sleep(0.05)
        return run

    def let_in(self):
        open(self.gate, "w").close()

    def test_a_tasks_next_run_joins_the_line_though_its_simulator_is_still_on(self):
        for sizes in ((), self.SIZES):
            with self.subTest(sizes=sizes):
                other = self.starts(BUSY_ID)
                self.assert_ends(self.starts(TASK))
                # The place it sees is the one the task's last run left.
                waiting = self.in_the_macs_line(LAST_ID)
                again = self.start("run", TASK, *sizes, *self.PROGRAM)
                self.assertEqual(again.stderr.readline(), self.AHEAD)
                self.let_in()
                self.assertEqual(waiting.stdout.readline(), "started\n")
                self.assertEqual(self.shutdowns(), [UDID])
                self.assert_ends(waiting)
                self.assertEqual(again.stdout.readline(), "started\n")
                self.assert_ends(again)
                self.assert_ends(other)
                self.run_command("sweep")
                os.remove(self.gate)
                open(self.marks, "w").close()

    def test_a_task_with_a_simulator_lets_another_task_have_the_place_that_comes_free(self):
        for sizes in ((), self.SIZES):
            with self.subTest(sizes=sizes):
                first = self.starts(TASK)
                other = self.starts(BUSY_ID)
                second = self.start("run", TASK, "--second", *sizes, *self.PROGRAM)
                self.assertIn("these are running", second.stderr.readline())
                behind = self.start("run", LAST_ID, *self.PROGRAM)
                self.assertEqual(behind.stderr.readline(), self.AHEAD)
                self.assert_ends(other)
                self.assertEqual(behind.stdout.readline(), "started\n")
                self.assertEqual(second.stderr.readline(), self.HAS_ONE)
                self.assertEqual(self.boots(), [UDID, BUSY_UDID, LAST_UDID])
                # With nobody else waiting the task may use both.
                self.assert_ends(behind)
                self.assertEqual(second.stdout.readline(), "started\n")
                self.assert_ends(second)
                self.assert_ends(first)
                self.run_command("sweep")
                open(self.marks, "w").close()

    def test_a_task_that_joined_while_the_run_stood_in_the_macs_line_goes_first(self):
        first = self.starts(TASK)
        second = self.in_the_macs_line(TASK, "--second")
        behind = self.start("run", LAST_ID, *self.PROGRAM)
        self.assertEqual(behind.stderr.readline(), self.AHEAD)
        self.let_in()
        self.assertEqual(behind.stdout.readline(), "started\n")
        self.assertEqual(self.boots(), [UDID, LAST_UDID])
        self.assert_ends(behind)
        self.assertEqual(second.stdout.readline(), "started\n")
        self.assert_ends(second)
        self.assert_ends(first)

    def test_a_simulator_up_booted_counts_as_the_tasks_one_and_its_own_runs_start_at_once(self):
        # A hot reload session, whose task then asks for a second simulator and for a run on the first.
        self.assertEqual(self.run_command("up", "--task", TASK).returncode, 0)
        other = self.starts(BUSY_ID)
        waiting = self.start("run", LAST_ID, *self.PROGRAM)
        self.assertIn("these are running", waiting.stderr.readline())
        second = self.start("up", TASK, "--second")
        self.assertEqual(second.stderr.readline(), self.AHEAD)
        later = self.start("run", OPEN_ID, *self.IPAD, *self.PROGRAM)
        self.assertEqual(later.stderr.readline(), "waiting in line: 2 runs are ahead\n")
        self.assert_ends(self.starts(TASK))
        self.assert_ends(other)
        self.assertEqual(waiting.stdout.readline(), "started\n")
        self.assert_ends(waiting)
        self.assertEqual(later.stdout.readline(), "started\n")
        self.assertEqual(self.boots(), [UDID, BUSY_UDID, LAST_UDID, OPEN_UDID])
        self.assert_ends(later)
        self.assertEqual(second.stdout.readline(), f"{NEW_UDID}\n")
        self.assert_ends(second)

    def test_a_tasks_own_waiting_run_is_not_another_task(self):
        first = self.starts(TASK)
        other = self.starts(BUSY_ID)
        second = self.start("run", TASK, "--second", *self.PROGRAM)
        self.assertIn("these are running", second.stderr.readline())
        third = self.start("run", TASK, "--second", *self.PROGRAM)
        self.assertEqual(third.stderr.readline(), self.AHEAD)
        self.assert_ends(other)
        self.assertEqual(second.stdout.readline(), "started\n")
        self.assert_ends(second)
        self.assertEqual(third.stdout.readline(), "started\n")
        self.assert_ends(third)
        self.assert_ends(first)

    # A run inside the Mac's line that asked for its task's second simulator held that line's memory for two and a half hours while it
    # waited for the place.

    def asks_inside(self, *command):
        """A sized run whose program asks for a second simulator, says how that ended, and ends."""
        words = " ".join(command)
        return self.start("run", TASK, *self.SIZES, "--no-udid", "--", "sh", "-c",
                          f'sh "$1" {words}; echo "second: $?"', "sh", self.script)

    def assert_refused(self, run, why):
        self.assertEqual(run.stdout.readline(), "second: 75\n")
        errors = run.communicate(timeout=60)[1]
        self.assertEqual(run.returncode, 0, errors)
        self.assertIn(f"refused to wait inside the Mac's line: {why}", errors)
        self.assertNotIn(NEW_UDID, self.boots())

    SECONDS = (("up", "--task", TASK, "--second"),
               ("run", "--task", TASK, "--second", "--no-udid", "--", "true"),
               ("run", "--task", TASK, "--second", "--processors", "2", "--memory-mib", "4000", "--no-udid", "--", "true"))

    def test_a_run_in_the_macs_line_never_waits_there_for_a_second_simulator(self):
        other = self.starts(BUSY_ID)
        for command in self.SECONDS:
            with self.subTest(command=command):
                self.assert_refused(self.asks_inside(*command), "no run is ahead")
        self.assert_ends(other)

    def test_a_run_in_the_macs_line_does_not_queue_there_for_a_second_simulator(self):
        # The first simulator is up, so the task's sized run starts at once though another task's run waits in the line.
        self.assertEqual(self.run_command("up", "--task", TASK).returncode, 0)
        other = self.starts(BUSY_ID)
        waiting = self.start("run", LAST_ID, *self.PROGRAM)
        self.assertIn("these are running", waiting.stderr.readline())
        for command in self.SECONDS:
            with self.subTest(command=command):
                self.assert_refused(self.asks_inside(*command), "1 run is ahead")
        self.assert_ends(other)
        self.assertEqual(waiting.stdout.readline(), "started\n")
        self.assert_ends(waiting)

    def test_a_run_in_the_macs_line_does_not_wait_there_for_a_run_on_its_second_simulator(self):
        beside = self.starts(TASK, "--second")
        open(self.marks, "w").close()
        for command in self.SECONDS[1:]:
            with self.subTest(command=command):
                self.assert_refused(self.asks_inside(*command), f"another run is using {NAME} 2")
        self.assert_ends(beside)

    def test_a_run_in_the_macs_line_takes_a_second_simulator_whose_place_is_free(self):
        for command in self.SECONDS:
            with self.subTest(command=command):
                run = self.asks_inside(*command)
                output, errors = run.communicate(timeout=60)
                self.assertEqual((run.returncode, output.splitlines()[-1]), (0, "second: 0"), errors)
                self.run_command("down", "--task", TASK, "--second")
        self.assertEqual(self.boots().count(NEW_UDID), 3)


if __name__ == "__main__":
    unittest.main()
