#!/usr/bin/env python3
"""Tests for how ios/Tools/task_simulator.sh keeps a simulator booted between runs, and waits for a place outside the Mac's
heavy-run line.

They run the script as test_task_simulator.py does, with its stand-ins. Run with: python3 ios/Tools/test_booted_simulators.py
"""
import os
import shutil
import subprocess
import time
import unittest

from test_task_simulator import (BASE_UDID, BUSY_ID, BUSY_UDID, LAST_ID, LAST_UDID, LINE_LIST, LIST_WITHOUT, OPEN_ID, OPEN_UDID, TASK, TOOLS, UDID, LineOfRuns, booted)

# A simulator stays booted between runs (the captain's ask: PraiseLineup's runs took so much processor time and memory
# that only a couple of its tasks could start; the approved plan's choice: stay booted 10 minutes after a run, still two
# at once). A boot costs more processor time than most runs, and a booted simulator that waits costs almost none.

LOAD_AXI = """#!/bin/sh
# Stands in for infinitary-load-axi run --processors <n> --memory-mib <n> -- <program>: notes the request in $PL_MARKS,
# the first time first boots the simulators the file $PL_TAKEN names, as runs that got their places while this one stood
# in the Mac's line, and runs the program.
echo "line $2 $3 $4 $5" >> "$PL_MARKS"
taken=$(cat "$PL_TAKEN" 2> /dev/null)
rm -f "$PL_TAKEN"
for udid in $taken; do
  lockf -k "$PL_LIST.lock" sh -c 'sed "$1" "$2" > "$2.new" && mv "$2.new" "$2"' sh "s/($udid) (Shutdown)/($udid) (Booted)/" "$PL_LIST"
done
shift 6
exec "$@"
"""


class BootedBetweenRuns(LineOfRuns):
    PROGRAM_ENDS = ("--", "xcodebuild", "test")

    def setUp(self):
        super().setUp()
        self.reads(LINE_LIST)

    def run_ends(self, task, seconds_ago, *options):
        """A run of this task that ended this long ago."""
        result = self.run_command("run", "--task", task, *options, *self.PROGRAM_ENDS)
        self.assertEqual(result.returncode, 0, result.stderr)
        udid = {OPEN_ID: OPEN_UDID, BUSY_ID: BUSY_UDID, TASK: UDID, LAST_ID: LAST_UDID}[task]
        ended = os.stat(self.waiting_record(udid)).st_mtime - seconds_ago
        os.utime(self.waiting_record(udid), (ended, ended))
        open(self.marks, "w").close()

    def shutdowns(self):
        return [line.split()[2] for line in self.changes().splitlines() if line.startswith("simctl shutdown ")]

    IPAD = ("--device", "iPad Pro 11-inch (M5)")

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

    def test_the_nightlys_reading_of_the_mac_first_shuts_down_what_waited_ten_minutes(self):
        tools = os.path.dirname(self.script)
        for script in ("nightly_pick.py", "nightly_summary.py"):
            shutil.copy(os.path.join(TOOLS, script), tools)
        top = os.path.join(self.tmp.name, "bin", "top")
        with open(top, "w") as f:
            f.write("#!/bin/sh\n")
        os.chmod(top, 0o755)
        self.run_ends(OPEN_ID, 9 * 60, *self.IPAD)
        self.run_ends(BUSY_ID, 10 * 60 + 1)
        result = subprocess.run(["python3", "-c", "import sys; sys.path.insert(0, sys.argv[1]); import nightly_pick; nightly_pick.reading()",
                                 tools], env=self.env, capture_output=True, text=True, timeout=60)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(self.shutdowns(), [BUSY_UDID])

    def test_after_down_a_run_leaves_the_simulator_waiting_again(self):
        for command in ("up", "down"):
            self.assertEqual(self.run_command(command, "--task", BUSY_ID).returncode, 0)
        self.run_ends(BUSY_ID, 11 * 60)
        result = self.run_command("up", "--task", TASK)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(self.shutdowns(), [BUSY_UDID])


class PlaceBeforeTheMacsLine(LineOfRuns):
    """run --processors --memory-mib (the approved plan: a run that waits for a simulator place holds no memory in the
    Mac's line; a run held 8,000 MiB there while two others used both places)."""

    SIZES = ("--processors", "4", "--memory-mib", "4000")
    ASKS = "line --processors 4 --memory-mib 4000"

    def setUp(self):
        super().setUp()
        path = os.path.join(self.tmp.name, "bin", "infinitary-load-axi")
        with open(path, "w") as f:
            f.write(LOAD_AXI)
        os.chmod(path, 0o755)
        self.env["PL_TAKEN"] = os.path.join(self.tmp.name, "taken.txt")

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
        with open(self.env["PL_TAKEN"], "w") as f:
            f.write(f"{OPEN_UDID} {BUSY_UDID}")
        waiting = self.start("run", TASK, *self.SIZES, *self.PROGRAM)
        self.assertIn("leaving the Mac's line", waiting.stderr.readline())
        self.assertIn("these are running", waiting.stderr.readline())
        self.assertEqual(self.changes(), self.ASKS + "\n")
        self.shuts_down(OPEN_UDID)
        self.assertEqual(waiting.stdout.readline(), "started\n")
        self.assertEqual(self.changes().splitlines()[1:3], [self.ASKS, f"simctl boot {UDID}"])
        self.assert_ends(waiting)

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
             f"simctl bootstatus {UDID} -b", f"xcodebuild -destination id={UDID}"],
        )


if __name__ == "__main__":
    unittest.main()
