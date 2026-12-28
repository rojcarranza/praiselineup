#!/usr/bin/env python3
"""Tests for what ios/Tools/task_simulator.sh does with simulators nothing uses, and for what a run in the line says of the ones ahead.

Intent, from the owner's ask ("we are always getting a memory problem", "check if there are alot of simulators that are not being
cleanup", "prevent waiting time and token on this") and the plan they approved for it: a booted simulator no build, test or up is using is
shut down while a run waits in the Mac's line; one no run has used for 24 hours is deleted, even while its task is open; and a waiting run
prints how many live runs are ahead when it joins and when that number changes, so nobody has to look again to know.

They run the script as test_task_simulator.py does, with its stand-ins. Run with: python3 ios/Tools/test_unused_simulators.py
"""
import os
import signal
import subprocess
import time
import unittest

from test_task_simulator import (BASE_UDID, BUSY_ID, BUSY_UDID, CLOSED_ID, LAST_ID, LAST_UDID, LINE_LIST, NAME, NEW_UDID, OPEN_ID,
                                 OPEN_UDID, TASK, UDID, LineOfRuns, booted)


class WaitingInTheMacsLine(LineOfRuns):
    """On December 28 an idle simulator held 2.9 GB for seven minutes, while the run first in the Mac's line was 2.5 GB short."""

    def setUp(self):
        super().setUp()
        self.reads(LINE_LIST)
        self.gate = os.path.join(self.tmp.name, "let-in")

    def in_the_macs_line(self, task, *options):
        """A sized run that stands in the Mac's line until let_in."""
        asked = self.changes().count("line ")
        self.env["PL_LINE_UNTIL"] = self.gate
        run = self.start("run", task, *options, *self.SIZES, *self.PROGRAM)
        del self.env["PL_LINE_UNTIL"]
        self.wait_until(lambda: self.changes().count("line ") > asked, run)
        return run

    def let_in(self):
        open(self.gate, "w").close()

    def wait_until(self, happened, run, seconds=30):
        """Returns once it happened; fails when the run ends first, or after longer than a busy Mac needs."""
        limit = time.monotonic() + seconds
        while not happened():
            self.assertIsNone(run.poll())
            self.assertLess(time.monotonic(), limit, "it never happened")
            time.sleep(0.05)

    def test_an_idle_simulator_is_shut_down_while_a_run_waits_in_the_macs_line(self):
        # Of another task, of the task whose run waits, and the one that run is for.
        for idle, udid, options in ((BUSY_ID, BUSY_UDID, ()), (OPEN_ID, OPEN_UDID, self.IPAD), (TASK, UDID, ())):
            with self.subTest(idle=idle):
                self.run_ends(idle, 0, *options)
                waiting = self.in_the_macs_line(TASK if idle != OPEN_ID else OPEN_ID)
                self.wait_until(self.shutdowns, waiting)
                self.assertEqual((self.shutdowns(), self.boots()), ([udid], []))
                self.let_in()
                self.assertEqual(waiting.stdout.readline(), "started\n")
                self.assert_ends(waiting)
                self.run_command("sweep")
                os.remove(self.gate)
                open(self.marks, "w").close()

    def test_a_simulator_whose_run_ends_meanwhile_is_shut_down_too_and_one_in_use_or_up_booted_is_not(self):
        self.assertEqual(self.run_command("up", "--task", BUSY_ID).returncode, 0)
        other = self.start("run", LAST_ID, *self.PROGRAM)
        self.assertEqual(other.stdout.readline(), "started\n")
        # A run on the simulator up booted needs no place, so it gets to the Mac's line.
        waiting = self.in_the_macs_line(BUSY_ID)
        self.assert_ends(other)
        self.wait_until(self.shutdowns, waiting)
        self.assertEqual(self.shutdowns(), [LAST_UDID])
        self.let_in()
        self.assertEqual(waiting.stdout.readline(), "started\n")
        self.assertEqual(self.shutdowns(), [LAST_UDID])
        self.assert_ends(waiting)

    def test_a_simulator_a_test_runs_on_stays_booted(self):
        self.run_ends(BUSY_ID, 60)
        self.run_ends(OPEN_ID, 0, *self.IPAD)
        # An xcodebuild started outside the script on the longest-waiting one.
        self.runs([(70001, "xcodebuild", f"xcodebuild -destination id={BUSY_UDID} test")])
        waiting = self.in_the_macs_line(TASK)
        self.wait_until(self.shutdowns, waiting)
        self.assertEqual(self.shutdowns(), [OPEN_UDID])

    def test_a_run_whose_own_simulator_was_shut_down_still_goes_before_a_later_one(self):
        self.assertEqual(self.run_command("up", "--task", BUSY_ID).returncode, 0)
        self.run_ends(TASK, 0)
        waiting = self.in_the_macs_line(TASK)
        later = self.start("run", LAST_ID, *self.PROGRAM)
        self.assertEqual(later.stderr.readline(), "waiting in line: 1 run is ahead\n")
        self.wait_until(self.shutdowns, waiting)
        self.let_in()
        self.assertEqual(waiting.stdout.readline(), "started\n")
        self.assertEqual(self.boots(), [UDID])
        self.assert_ends(waiting)
        self.assertEqual(later.stdout.readline(), "started\n")
        self.assert_ends(later)

    def test_a_run_the_macs_line_lets_in_at_once_uses_its_booted_simulator(self):
        # Seconds between looks as on a real Mac, so that a busy one does not make this run wait long enough.
        self.env["PL_SIM_POLL"] = "5"
        self.run_ends(TASK, 0)
        result = self.run_command("run", "--task", TASK, *self.SIZES, *self.PROGRAM_ENDS)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual((self.shutdowns(), self.boots()), ([], []))


class UnusedForADay(LineOfRuns):
    """The two Macs held 62 task simulators of 38 open tasks, each on the disk until its task closed."""

    HOUR = 60 * 60
    DAY = 24 * HOUR

    def setUp(self):
        super().setUp()
        for task_id in (TASK, OPEN_ID, BUSY_ID, LAST_ID, CLOSED_ID):
            os.makedirs(os.path.join(self.home, "Library", "Application Support", "infinitary", "worktrees", task_id))
        self.reads(LINE_LIST)

    def last_changed(self, udid, name, seconds_ago, state=1):
        """The simulator's record as CoreSimulator leaves it, last written when the simulator last booted or shut down."""
        self.record(udid, name, state)
        then = time.time() - seconds_ago
        os.utime(os.path.join(self.devices, udid, "device.plist"), (then, then))

    def deleted(self):
        return [line.split()[2] for line in self.changes().splitlines() if line.startswith("simctl delete ")]

    def test_the_next_run_or_up_of_any_task_deletes_one_unused_for_24_hours(self):
        self.last_changed(OPEN_UDID, f"PL-{OPEN_ID} iPad Pro 11-inch (M5)", self.DAY - self.HOUR)
        for command in (("run", *self.PROGRAM_ENDS), ("up",)):
            with self.subTest(command=command[0]):
                self.reads(LINE_LIST)
                open(self.marks, "w").close()
                self.last_changed(BUSY_UDID, f"PL-{BUSY_ID} iPhone 18 Pro", self.DAY + 1)
                result = self.run_command(command[0], "--task", TASK, *command[1:])
                self.assertEqual(result.returncode, 0, result.stderr)
                self.assertEqual(self.deleted(), [BUSY_UDID])
                self.assertIn(f"deleted PL-{BUSY_ID} iPhone 18 Pro, which nothing had used for 24 hours", result.stderr)
                self.run_script("down")

    def test_its_tasks_next_run_makes_a_new_one_from_the_base(self):
        self.reads(LINE_LIST + f"    PL-base iOS-27-0 iPhone 18 Pro ({BASE_UDID}) (Shutdown) \n")
        state = os.path.dirname(self.waiting_record(BASE_UDID))
        os.makedirs(state)
        open(os.path.join(state, BASE_UDID + ".settled"), "w").close()
        self.last_changed(BUSY_UDID, f"PL-{BUSY_ID} iPhone 18 Pro", 2 * self.DAY)
        self.assertEqual(self.run_command("up", "--task", TASK).returncode, 0)
        result = self.run_command("run", "--task", BUSY_ID, *self.PROGRAM_ENDS)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertIn(f"simctl clone {BASE_UDID} PL-{BUSY_ID} iPhone 18 Pro\n", self.changes())
        self.assertEqual(self.boots(), [UDID, NEW_UDID])

    def test_no_other_simulator_is_deleted_however_old(self):
        others = (
            # In use, though it was booted two days ago; the command's own; the bases, the gate's and a stock one; another tool's.
            (BUSY_UDID, f"PL-{BUSY_ID} iPhone 18 Pro", "Booted"),
            (UDID, NAME, "Shutdown"),
            (BASE_UDID, "PL-base iOS-27-0 iPhone 18 Pro", "Shutdown"),
            ("834A1AC5-C8C5-4557-BAE7-C074F6A24F18", "PL-gate iPhone 18 Pro", "Shutdown"),
            ("1DC11047-7A63-4FEF-B759-268D230A24BC", "PL-gate run 91293 iPhone 18 Pro", "Shutdown"),
            ("A925741C-8F0D-47ED-8031-5527B831ECCD", "iPhone 18 Pro", "Shutdown"),
            ("B0A1D8E2-7C4F-4E0B-8F6A-1D2C3B4A5E60", "DEMO-0badc0de iPhone 18 Pro", "Shutdown"),
            # A boot under way.
            (LAST_UDID, f"PL-{LAST_ID} iPhone 18 Pro", "Booting"),
        )
        self.reads("== Devices ==\n-- iOS 27.0 --\n" + "".join(f"    {name} ({udid}) ({state})\n" for udid, name, state in others))
        for udid, name, _ in others:
            self.last_changed(udid, name, 2 * self.DAY)
        self.runs([(70001, "xcodebuild", f"xcodebuild -destination id={BUSY_UDID} test")])
        process = self.start("up", TASK)
        self.assertIn("these are running", process.stderr.readline())
        self.assertEqual(self.changes(), "")

    def test_one_up_booted_is_kept_and_one_a_run_left_booted_is_deleted(self):
        self.assertEqual(self.run_command("up", "--task", OPEN_ID, *self.IPAD).returncode, 0)
        self.run_ends(BUSY_ID, self.DAY + 1)
        # Only now, as that run would delete one that looks unused, and run_ends forgets what it did.
        self.last_changed(OPEN_UDID, f"PL-{OPEN_ID} iPad Pro 11-inch (M5)", 2 * self.DAY, state=3)
        self.last_changed(BUSY_UDID, f"PL-{BUSY_ID} iPhone 18 Pro", 2 * self.DAY, state=3)
        result = self.run_script("up")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual((self.shutdowns(), self.deleted()), ([BUSY_UDID], [BUSY_UDID]))


class RunsAhead(LineOfRuns):
    """223 wakes in three days only told that a run still waited: a run said that another was ahead, and never how many."""

    def test_a_waiting_run_says_how_many_are_ahead_when_it_joins_and_when_that_changes(self):
        self.reads(booted(OPEN_UDID, BUSY_UDID))
        first = self.start("run", TASK, *self.PROGRAM)
        self.assertEqual(first.stderr.readline(), "waiting in line: no run is ahead, but at most 2 task simulators run at once on this Mac, "
                         f"and these are running: PL-{OPEN_ID} iPad Pro 11-inch (M5), PL-{BUSY_ID} iPhone 18 Pro\n")
        second = self.start("run", CLOSED_ID, *self.PROGRAM)
        self.assertEqual(second.stderr.readline(), "waiting in line: 1 run is ahead\n")
        third = self.start("run", LAST_ID, *self.PROGRAM)
        self.assertEqual(third.stderr.readline(), "waiting in line: 2 runs are ahead\n")
        # The first leaves, stopped; the second, which the third stands behind, still waits. A stopped one keeps its place but is not live.
        os.killpg(first.pid, signal.SIGTERM)
        first.wait(timeout=60)
        self.assertEqual(third.stderr.readline(), "waiting in line: 1 run is ahead\n")
        self.assertIn("no run is ahead", second.stderr.readline())
        os.killpg(second.pid, signal.SIGTERM)
        second.wait(timeout=60)
        self.assertIn("no run is ahead", third.stderr.readline())


if __name__ == "__main__":
    unittest.main()
