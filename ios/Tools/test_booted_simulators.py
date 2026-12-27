#!/usr/bin/env python3
"""Tests for how ios/Tools/task_simulator.sh keeps a simulator booted between runs, waits for a place outside the Mac's
heavy-run line, and lets one run at a time use a simulator.

They run the script as test_task_simulator.py does, with its stand-ins. Run with: python3 ios/Tools/test_booted_simulators.py
"""
import os
import signal
import subprocess
import time
import unittest

from test_task_simulator import (BASE_UDID, BUSY_ID, BUSY_UDID, HOLD, LAST_ID, LAST_UDID, LINE_LIST, LIST_WITHOUT, NAME, OPEN_ID, OPEN_UDID, TASK, UDID, LineOfRuns, booted)

# A simulator stays booted between runs (the owner's ask: PraiseLineup's runs took so much processor time and memory
# that only a couple of its tasks could start; the approved plan's choice: stay booted 10 minutes after a run, still two
# at once). A boot costs more processor time than most runs, and a booted simulator that waits costs almost none.


class BootedBetweenRuns(LineOfRuns):
    def setUp(self):
        super().setUp()
        self.reads(LINE_LIST)

    def test_a_later_run_does_not_boot_again(self):
        self.run_ends(TASK, 0)
        result = self.run_command("run", "--task", TASK, *self.PROGRAM_ENDS)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(self.boots(), [])
        self.assertEqual(self.shutdowns(), [])

    def test_the_next_run_or_up_of_any_task_shuts_down_a_simulator_that_waited_ten_minutes(self):
        for command in (("run", "--task", TASK, *self.PROGRAM_ENDS), ("up", "--task", TASK)):
            for seconds, expired in ((9 * 60, []), (10 * 60 + 1, [BUSY_UDID])):
                with self.subTest(command=command[0], seconds=seconds):
                    self.reads(LINE_LIST)
                    self.run_ends(BUSY_ID, seconds)
                    result = self.run_command(*command)
                    self.assertEqual(result.returncode, 0, result.stderr)
                    self.assertEqual(self.shutdowns(), expired)
                    self.run_command("sweep")

    def test_a_tasks_own_simulator_is_used_again_however_long_it_waited(self):
        self.run_ends(TASK, 60 * 60)
        result = self.run_command("run", "--task", TASK, *self.PROGRAM_ENDS)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual((self.boots(), self.shutdowns()), ([], []))

    def test_a_run_with_no_free_place_shuts_down_the_longest_waiting_simulator_at_once(self):
        self.run_ends(OPEN_ID, 60, *self.IPAD)
        self.run_ends(BUSY_ID, 120)
        result = self.run_command("run", "--task", TASK, *self.PROGRAM_ENDS)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(self.shutdowns(), [BUSY_UDID])
        self.assertEqual(self.boots(), [UDID])
        self.assertNotIn("waiting in line", result.stderr)

    def test_a_simulator_a_test_runs_on_is_never_shut_down_to_make_room(self):
        self.run_ends(OPEN_ID, 120, *self.IPAD)
        self.run_ends(BUSY_ID, 60)
        # Longest waiting, but an xcodebuild outside the script has since started on it.
        self.runs([(70001, "xcodebuild", f"xcodebuild -destination id={OPEN_UDID} test")])
        result = self.run_command("run", "--task", TASK, *self.PROGRAM_ENDS)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(self.shutdowns(), [BUSY_UDID])

    def test_a_simulator_up_booted_keeps_its_place_through_runs_and_time(self):
        # A hot reload session, or work by hand between commands, with a run on the same simulator meanwhile.
        for command in (("up", "--task", BUSY_ID), ("run", "--task", BUSY_ID, *self.PROGRAM_ENDS)):
            self.assertEqual(self.run_command(*command).returncode, 0)
        # The other one ended last, so a simulator up booted that counted as waiting would be the longest-waiting.
        self.run_ends(OPEN_ID, 0, *self.IPAD)
        open(self.marks, "w").close()
        result = self.run_command("run", "--task", TASK, *self.PROGRAM_ENDS)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(self.shutdowns(), [OPEN_UDID])

    def test_a_run_that_makes_a_simulator_holds_no_lock_meanwhile(self):
        # xcrun's clone waits for the test, as making a base takes minutes; down takes the lock every claim takes.
        gate = os.path.join(self.tmp.name, "gate")
        os.mkfifo(gate)
        xcrun = os.path.join(self.tmp.name, "bin", "xcrun")
        with open(xcrun) as f:
            stand_in = f.read()
        with open(xcrun, "w") as f:
            f.write(stand_in.replace("\n", '\n[ "$2" != clone ] || cat "%s" > /dev/null\n' % gate, 1))
        self.reads(LIST_WITHOUT)
        making = self.start("run", TASK, *self.PROGRAM)
        while "simctl shutdown " + BASE_UDID not in self.changes():
            self.assertIsNone(making.poll())
        result = self.run_command("down", "--task", BUSY_ID)
        self.assertEqual(result.returncode, 0, result.stderr)
        # down ran while the simulator was still being made, not once the run had been given up on.
        self.assertIsNone(making.poll())
        with open(gate, "w"):
            pass
        self.assertEqual(making.stdout.readline(), "started\n")
        self.assert_ends(making)

    def up_booting(self, task):
        """An up of this task stopped in the middle of its boot; returns it and what lets the boot finish."""
        gate = os.path.join(self.tmp.name, "gate")
        os.mkfifo(gate)
        xcrun = os.path.join(self.tmp.name, "bin", "xcrun")
        with open(xcrun) as f:
            stand_in = f.read()
        with open(xcrun, "w") as f:
            f.write(stand_in.replace("\n", '\n[ "$2" != bootstatus ] || { : > "%s.at"; cat "%s" > /dev/null; }\n' % (gate, gate), 1))
        up = self.start("up", task)
        while not os.path.exists(gate + ".at"):
            self.assertIsNone(up.poll())
            time.sleep(0.05)

        def finish():
            with open(gate, "w"):
                pass
        return up, finish

    # The two orders docs/state-machines/TaskSimulators.tla found against its rules.

    def test_a_down_while_up_still_boots_is_refused(self):
        self.env["PL_PS_REAL"] = "1"
        up, finish = self.up_booting(TASK)
        result = self.run_command("down", "--task", TASK)
        self.assertEqual(result.returncode, 1, result.stderr)
        self.assertIn("left running", result.stderr)
        self.assertEqual(self.shutdowns(), [])
        finish()
        self.assertEqual(up.stdout.readline(), f"{UDID}\n")
        self.assert_ends(up)

    def test_a_run_that_ends_while_up_boots_after_a_down_leaves_it_up(self):
        self.env["PL_PS_REAL"] = "1"
        run = self.start("run", TASK, *self.PROGRAM)
        self.assertEqual(run.stdout.readline(), "started\n")
        self.reads(booted(UDID))
        up, finish = self.up_booting(TASK)
        self.run_command("down", "--task", TASK)
        self.assert_ends(run)
        finish()
        self.assertEqual(up.stdout.readline(), f"{UDID}\n")
        self.assert_ends(up)
        self.assertFalse(os.path.exists(self.waiting_record(UDID)), "another command would shut it down as waiting")

    def test_a_down_refused_while_a_run_holds_the_simulator_still_lets_it_expire(self):
        self.env["PL_PS_REAL"] = "1"
        self.assertEqual(self.run_command("up", "--task", BUSY_ID).returncode, 0)
        run = self.start("run", BUSY_ID, *self.PROGRAM)
        self.assertEqual(run.stdout.readline(), "started\n")
        result = self.run_command("down", "--task", BUSY_ID)
        self.assertEqual(result.returncode, 1, result.stderr)
        self.assertIn("left running", result.stderr)
        self.assert_ends(run)
        self.assertTrue(os.path.exists(self.waiting_record(BUSY_UDID)), "the run left it as one up booted")
        ended = os.stat(self.waiting_record(BUSY_UDID)).st_mtime - (10 * 60 + 1)
        os.utime(self.waiting_record(BUSY_UDID), (ended, ended))
        open(self.marks, "w").close()
        result = self.run_command("up", "--task", TASK)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(self.shutdowns(), [BUSY_UDID])


class PlaceBeforeTheMacsLine(LineOfRuns):
    """run --processors --memory-mib (the approved plan: a run that waits for a simulator place holds no memory in the
    Mac's line; a run held 8,000 MiB there while two others used both places)."""

    ASKS = "line --processors 4 --memory-mib 4000"

    def test_a_run_joins_the_macs_line_only_once_a_simulator_place_is_free(self):
        self.reads(booted(OPEN_UDID, BUSY_UDID))
        waiting = self.start("run", TASK, *self.SIZES, *self.PROGRAM)
        self.assertIn("these are running", waiting.stderr.readline())
        self.assertEqual(self.changes(), "")
        self.shuts_down(OPEN_UDID)
        self.assertEqual(waiting.stdout.readline(), "started\n")
        self.assertEqual(self.changes().splitlines()[:2], [self.ASKS, f"simctl boot {UDID}"])
        self.assert_ends(waiting)

    def test_a_run_that_lost_its_place_in_the_macs_line_leaves_that_line_to_wait(self):
        self.reads(LINE_LIST)
        self.taken_in_the_macs_line(OPEN_UDID, BUSY_UDID)
        waiting = self.start("run", TASK, *self.SIZES, *self.PROGRAM)
        self.assertIn("leaving the Mac's line", waiting.stderr.readline())
        self.assertIn("these are running", waiting.stderr.readline())
        self.assertEqual(self.changes(), self.ASKS + "\n")
        self.shuts_down(OPEN_UDID)
        self.assertEqual(waiting.stdout.readline(), "started\n")
        self.assertEqual(self.changes().splitlines()[1:3], [self.ASKS, f"simctl boot {UDID}"])
        self.assert_ends(waiting)

    def test_a_run_that_lost_its_place_waits_again_while_another_for_its_simulator_turns_to_the_macs_line(self):
        # Issue #1431, in the order docs/state-machines/TaskSimulators.tla found: the other run removed what this one had yet to read.
        self.reads(booted(UDID))
        first_in, first_ends, second_in = (os.path.join(self.tmp.name, name) for name in ("first-in", "first-ends", "second-in"))
        self.env.update(PL_LINE_UNTIL=first_in, PL_LINE_ENDS=first_ends)
        first = self.start("run", TASK, *self.SIZES, *self.PROGRAM_ENDS)
        self.wait_for_asks(1, first)
        self.reads(booted(OPEN_UDID, BUSY_UDID))
        del self.env["PL_LINE_ENDS"]
        self.env["PL_LINE_UNTIL"] = second_in
        second = self.start("run", TASK, *self.SIZES, *self.PROGRAM_ENDS)
        self.assertIn("these are running", second.stderr.readline())
        open(first_in, "w").close()
        self.assertIn("leaving the Mac's line", first.stderr.readline())
        self.shuts_down(OPEN_UDID)
        self.wait_for_asks(2, second)
        open(first_ends, "w").close()
        self.assertIn("another run is ahead", first.stderr.readline())
        open(second_in, "w").close()
        for run in (first, second):
            self.assert_ends(run)
        self.assertEqual(self.changes().count("xcodebuild test\n"), 2)

    def wait_for_asks(self, count, run):
        """Returns once the Mac's line was asked this many times; the run that asks last has not ended by then."""
        while self.changes().count(self.ASKS) < count:
            self.assertIsNone(run.poll())
            time.sleep(0.05)

    # The place a run keeps in the line for simulators while it stands in the Mac's line must not stop the runs behind it for good.

    def test_a_run_cancelled_in_the_macs_line_leaves_the_line_for_simulators(self):
        self.reads(booted(OPEN_UDID, BUSY_UDID))
        self.env["PL_LINE_STATUS"] = "143"
        front = self.start("run", TASK, *self.SIZES, *self.PROGRAM)
        self.assertIn("these are running", front.stderr.readline())
        behind = self.start("run", LAST_ID, *self.PROGRAM)
        self.assertIn("another run is ahead", behind.stderr.readline())
        self.shuts_down(OPEN_UDID)
        self.assertEqual(front.wait(timeout=60), 143)
        self.assertEqual(behind.stdout.readline(), "started\n")
        self.assertEqual(self.boots(), [LAST_UDID])
        self.assert_ends(behind)

    def test_a_run_put_inside_the_macs_line_goes_ahead_of_one_that_waits_for_its_memory(self):
        self.reads(booted(OPEN_UDID, BUSY_UDID))
        self.env["PL_LINE_UNTIL"] = os.path.join(self.tmp.name, "memory-is-free")
        front = self.start("run", TASK, *self.SIZES, *self.PROGRAM)
        self.assertIn("these are running", front.stderr.readline())
        self.env["INFINITARY_LOAD_HOLD"] = HOLD
        inside = self.start("run", LAST_ID, *self.PROGRAM)
        self.assertIn("another run is ahead", inside.stderr.readline())
        self.shuts_down(OPEN_UDID)
        self.assertEqual(inside.stdout.readline(), "started\n")
        self.assertEqual(self.boots(), [LAST_UDID])
        self.assert_ends(inside)
        with open(self.env["PL_LINE_UNTIL"], "w"):
            pass
        self.assertEqual(front.stdout.readline(), "started\n")
        self.assert_ends(front)

    def test_it_makes_room_only_once_the_macs_line_let_it_start(self):
        self.reads(booted(BUSY_UDID))
        self.assertEqual(self.run_command("run", "--task", OPEN_ID, "--device", "iPad Pro 11-inch (M5)", "--", "xcodebuild",
                                          "test").returncode, 0)
        open(self.marks, "w").close()
        self.env["PL_XCODEBUILD_STATUS"] = "65"
        result = self.run_command("run", "--task", TASK, *self.SIZES, "--", "xcodebuild", "-destination", "id={udid}")
        self.assertEqual(result.returncode, 65, result.stderr)
        self.assertEqual(
            self.changes().splitlines(),
            [self.ASKS, f"simctl shutdown {OPEN_UDID}", f"simctl boot {UDID}",
             f"simctl bootstatus {UDID} -b", f"simctl bootstatus {UDID} -b",
             f"simctl uninstall {UDID} com.rojcarranza.praiselineup", f"xcodebuild -destination id={UDID}"],
        )


class OneRunOnASimulator(LineOfRuns):
    """A run waits for another on its simulator (issue #1433, whose first test is in test_task_simulator.py), in the harder orders."""

    USING = f"waiting in line: another run is using {NAME}\n"

    def test_a_run_let_in_by_the_macs_line_gives_its_memory_back_while_another_uses_its_simulator(self):
        self.reads(booted(UDID))
        self.env["PL_LINE_UNTIL"] = os.path.join(self.tmp.name, "let-in")
        sized = self.start("run", TASK, *self.SIZES, *self.PROGRAM)
        while "line " not in self.changes():
            self.assertIsNone(sized.poll())
            time.sleep(0.05)
        first = self.start("run", TASK, *self.PROGRAM)
        self.assertEqual(first.stdout.readline(), "started\n")
        open(self.env["PL_LINE_UNTIL"], "w").close()
        self.assertEqual(sized.stderr.readline(), f"another run is using {NAME}: leaving the Mac's line to wait for it\n")
        self.assertEqual(sized.stderr.readline(), self.USING)
        self.assertEqual(self.changes().count("simctl uninstall"), 1)
        self.assert_ends(first)
        self.assertEqual(sized.stdout.readline(), "started\n")
        self.assert_ends(sized)

    def test_a_run_waits_for_a_stopped_run_until_its_program_has_ended(self):
        # The Mac's line stops a run's whole process group, and xcodebuild takes a while to end its tests.
        self.reads(LINE_LIST)
        first = self.start("run", TASK, "--", "sh", "-c", "trap 'echo ending' TERM; echo started; while ! read -r line; do :; done")
        self.assertEqual(first.stdout.readline(), "started\n")
        os.killpg(first.pid, signal.SIGTERM)
        self.assertEqual(first.stdout.readline(), "ending\n")
        second = self.start("run", TASK, *self.PROGRAM)
        self.assertEqual(second.stderr.readline(), self.USING)
        first.communicate("end\n", timeout=60)
        self.assertEqual(first.returncode, 143)
        self.assertEqual(second.stdout.readline(), "started\n")
        self.assert_ends(second)

    def test_a_run_waiting_for_its_simulator_holds_up_no_other_run(self):
        # Both wait for a place; the first boots their simulator, and the second then waits for it, not for a place.
        self.reads(booted(OPEN_UDID, BUSY_UDID))
        first = self.start("run", TASK, *self.PROGRAM)
        self.assertIn("these are running", first.stderr.readline())
        second = self.start("run", TASK, *self.PROGRAM)
        self.assertIn("another run is ahead", second.stderr.readline())
        self.shuts_down(OPEN_UDID)
        self.assertEqual(first.stdout.readline(), "started\n")
        self.assertEqual(second.stderr.readline(), self.USING)
        self.shuts_down(BUSY_UDID)
        other = self.start("run", LAST_ID, *self.PROGRAM)
        self.assertEqual(other.stdout.readline(), "started\n")
        for run in (other, first):
            self.assert_ends(run)
        self.assertEqual(second.stdout.readline(), "started\n")
        self.assert_ends(second)

    def test_an_up_or_a_run_inside_a_run_of_its_simulator_does_not_wait(self):
        # A hot reload session starts with an up inside a run.
        self.reads(LINE_LIST)
        steps = 'sh "$1" up --task "$2" && sh "$1" run --task "$2" -- echo inside'
        result = self.run_command("run", "--task", TASK, "--", "sh", "-c", steps, "sh", self.script, TASK)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(result.stdout, f"{UDID}\ninside\n")
        self.assertNotIn("waiting", result.stderr)


if __name__ == "__main__":
    unittest.main()
