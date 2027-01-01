#!/usr/bin/env python3
"""Tests for how ios/Tools/task_simulator.sh keeps a simulator booted between runs, waits for a place outside the Mac's
heavy-run line, keeps the place of a stopped wait, lets one run at a time use a simulator, and counts the simulators of all
apps that use it (issue #1400).

They run the script as test_task_simulator.py does, with its stand-ins. Run with: python3 ios/Tools/test_booted_simulators.py
"""
import os
import signal
import subprocess
import time
import unittest
import uuid

from test_task_simulator import (BASE_UDID, BUSY_ID, BUSY_UDID, CLOSED_ID, CLOSED_UDID, HOLD, LAST_ID, LAST_UDID, LINE_LIST,
                                 LIST_WITHOUT, NAME, OPEN_ID, OPEN_UDID, OTHER_APP, TASK, UDID, LineOfRuns, booted, settings)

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

    # The two orders proofs/tla/TaskSimulators.tla found against its rules.

    def reads_real_processes(self, stands_for):
        """Lets the script see the holder a run really starts, in the Mac's own process list. Returns the fresh id the simulator gets
        for it, which keeps the holders of other tests running at the same time out of this reading."""
        udid = str(uuid.uuid4()).upper()
        self.env["PL_PS_REAL"] = "1"
        with open(self.list_file) as f:
            self.reads(f.read().replace(stands_for, udid))
        return udid

    def test_a_down_while_up_still_boots_is_refused(self):
        udid = self.reads_real_processes(UDID)
        up, finish = self.up_booting(TASK)
        result = self.run_command("down", "--task", TASK)
        self.assertEqual(result.returncode, 1, result.stderr)
        self.assertIn("left running", result.stderr)
        self.assertEqual(self.shutdowns(), [])
        finish()
        self.assertEqual(up.stdout.readline(), f"{udid}\n")
        self.assert_ends(up)

    def test_a_run_that_ends_while_up_boots_after_a_down_leaves_it_up(self):
        udid = self.reads_real_processes(UDID)
        run = self.start("run", TASK, *self.PROGRAM)
        self.assertEqual(run.stdout.readline(), "started\n")
        self.reads(booted(UDID).replace(UDID, udid))
        up, finish = self.up_booting(TASK)
        self.run_command("down", "--task", TASK)
        self.assert_ends(run)
        finish()
        self.assertEqual(up.stdout.readline(), f"{udid}\n")
        self.assert_ends(up)
        self.assertFalse(os.path.exists(self.waiting_record(udid)), "another command would shut it down as waiting")

    def test_a_down_refused_while_a_run_holds_the_simulator_still_lets_it_expire(self):
        udid = self.reads_real_processes(BUSY_UDID)
        self.assertEqual(self.run_command("up", "--task", BUSY_ID).returncode, 0)
        run = self.start("run", BUSY_ID, *self.PROGRAM)
        self.assertEqual(run.stdout.readline(), "started\n")
        result = self.run_command("down", "--task", BUSY_ID)
        self.assertEqual(result.returncode, 1, result.stderr)
        self.assertIn("left running", result.stderr)
        self.assert_ends(run)
        self.assertTrue(os.path.exists(self.waiting_record(udid)), "the run left it as one up booted")
        ended = os.stat(self.waiting_record(udid)).st_mtime - (10 * 60 + 1)
        os.utime(self.waiting_record(udid), (ended, ended))
        open(self.marks, "w").close()
        result = self.run_command("up", "--task", TASK)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(self.shutdowns(), [udid])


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

    def test_the_program_learns_how_many_processors_its_run_declared(self):
        # The chart fit test held 6.6 cores in a run that had declared 4; its helper reads this figure (BoundedParallelTests).
        self.reads(LINE_LIST)
        tells = ("--no-udid", "--", "sh", "-c", 'echo "told ${TEST_RUNNER_PL_TEST_PROCESSORS-nothing}"')
        for sizes, told in ((("--processors", "2", "--memory-mib", "4000"), "told 2\n"), ((), "told nothing\n")):
            with self.subTest(sizes=sizes):
                result = self.run_command("run", "--task", TASK, *sizes, *tells)
                self.assertEqual((result.returncode, result.stdout), (0, told), result.stderr)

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
        # Issue #1431, in the order proofs/tla/TaskSimulators.tla found: the other run removed what this one had yet to read.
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
        self.assertIn("1 run is ahead", first.stderr.readline())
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
        self.assertIn("1 run is ahead", behind.stderr.readline())
        self.shuts_down(OPEN_UDID)
        self.assertEqual(front.wait(timeout=60), 143)
        self.assertEqual(behind.stdout.readline(), "started\n")
        self.assertEqual(self.boots(), [LAST_UDID])
        self.assert_ends(behind)

    # Takes the next place in the line and waits there, as an older copy of the script does for a run put inside the Mac's line by hand.
    OLDER_COPY = 'exec 8>> "$1"; lockf -s 8; printf "%s holds-memory\\n%s\\n%s\\n" "$$" "$2" "$3" > "$1"; echo waiting; cat'

    def test_a_run_with_sizes_gives_up_its_turn_to_an_older_copys_run_that_waits_inside_the_macs_line(self):
        self.reads(LINE_LIST)
        self.env["PL_LINE_UNTIL"] = os.path.join(self.tmp.name, "memory-is-free")
        front = self.start("run", TASK, *self.SIZES, *self.PROGRAM)
        self.wait_for_asks(1, front)
        line = os.path.join(self.home, "Library", "Caches", "praiselineup", "task-simulators")
        turn = next(name for name in os.listdir(line) if name.isdigit())
        place = os.path.join(line, str(int(turn) + 1))
        older = subprocess.Popen(["sh", "-c", self.OLDER_COPY, "sh", place, LAST_ID, f"PL-{LAST_ID} iPhone 18 Pro"], text=True,
                                 stdin=subprocess.PIPE, stdout=subprocess.PIPE, start_new_session=True)
        self.addCleanup(older.communicate)
        self.addCleanup(self.stop, older)
        self.assertEqual(older.stdout.readline(), "waiting\n")
        until = time.monotonic() + 60
        while os.path.exists(os.path.join(line, turn)):
            self.assertLess(time.monotonic(), until, "the run with sizes kept its turn")
            time.sleep(0.05)
        older.communicate(timeout=60)
        os.remove(place)
        open(self.env["PL_LINE_UNTIL"], "w").close()
        self.assertEqual(front.stdout.readline(), "started\n")
        self.assert_ends(front)

    # A command put inside the Mac's line by hand, against AGENTS.md, held that line's memory for as long as it waited for its simulator.

    INSIDE = (("up",), ("run", "--no-udid", "--", "true"), ("run", *LineOfRuns.SIZES, "--no-udid", "--", "true"))

    def inside(self, command, *options, task=TASK):
        self.env["INFINITARY_LOAD_HOLD"] = HOLD
        try:
            return self.start(command, task, *options)
        finally:
            del self.env["INFINITARY_LOAD_HOLD"]

    def assert_refused(self, run, why):
        self.assertIn(f"refused to wait inside the Mac's line: {why}", run.stderr.readline())
        self.assertEqual(run.wait(timeout=60), 75)
        self.assertEqual(self.boots(), [])

    def test_a_run_put_inside_the_macs_line_is_refused_behind_one_that_waits_for_its_memory(self):
        self.reads(booted(OPEN_UDID, BUSY_UDID))
        self.env["PL_LINE_UNTIL"] = os.path.join(self.tmp.name, "memory-is-free")
        front = self.start("run", TASK, *self.SIZES, *self.PROGRAM)
        self.assertIn("these are running", front.stderr.readline())
        self.shuts_down(OPEN_UDID)
        self.wait_for_asks(1, front)
        self.assert_refused(self.inside(*self.INSIDE[1], task=LAST_ID), "1 run is ahead")
        with open(self.env["PL_LINE_UNTIL"], "w"):
            pass
        self.assertEqual(front.stdout.readline(), "started\n")
        self.assertEqual(self.boots(), [UDID])
        self.assert_ends(front)

    def test_a_command_put_inside_the_macs_line_never_waits_there_for_a_place(self):
        self.reads(booted(OPEN_UDID, BUSY_UDID))
        for command in self.INSIDE:
            with self.subTest(command=command):
                self.assert_refused(self.inside(*command), "no run is ahead")

    def test_a_run_put_inside_the_macs_line_does_not_wait_there_for_another_run_on_its_simulator(self):
        self.reads(LINE_LIST)
        other = self.start("run", TASK, *self.PROGRAM)
        self.assertEqual(other.stdout.readline(), "started\n")
        open(self.marks, "w").close()
        for command in self.INSIDE[1:]:
            with self.subTest(command=command):
                self.assert_refused(self.inside(*command), f"another run is using {NAME}")
        self.assert_ends(other)

    def test_a_command_put_inside_the_macs_line_takes_a_place_that_is_free(self):
        self.reads(booted(BUSY_UDID))
        for command in self.INSIDE:
            with self.subTest(command=command):
                self.assert_ends(self.inside(*command))
                self.run_command("down", "--task", TASK)
        self.assertEqual(self.boots(), [UDID] * 3)

    def test_it_makes_room_only_once_the_macs_line_let_it_start(self):
        self.reads(booted(BUSY_UDID))
        self.assertEqual(self.run_command("run", "--task", OPEN_ID, *self.IPAD, *self.PROGRAM_ENDS).returncode, 0)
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
        first = self.start("run", TASK, "--no-udid", "--", "sh", "-c",
                           "trap 'echo ending' TERM; echo started; while ! read -r line; do :; done")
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
        self.assertIn("1 run is ahead", second.stderr.readline())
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
        steps = 'sh "$1" up --task "$2" && sh "$1" run --task "$2" --no-udid -- echo inside'
        result = self.run_command("run", "--task", TASK, "--no-udid", "--", "sh", "-c", steps, "sh", self.script, TASK)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(result.stdout, f"{UDID}\ninside\n")
        self.assertNotIn("waiting", result.stderr)


class StoppedWaits(LineOfRuns):
    """A run or up stopped while it waits, by a time limit or a kill, gets its place back when it runs again (the owner's pick: "stopped
    waits keep their place"; five runs in one day each lost up to an hour in the line that way), and holds nobody up meanwhile."""

    PLACE_BACK = "taking back the place in the line that a stopped command kept\n"

    def stopped(self, process, sent=signal.SIGTERM):
        """Stops the command and all it started, as a time limit does."""
        os.killpg(process.pid, sent)
        process.wait(timeout=60)

    def waits(self, command, task, *options, says="1 run is ahead"):
        process = self.start(command, task, *options)
        self.assertIn(says, process.stderr.readline())
        return process

    def test_a_stopped_wait_that_runs_again_starts_before_the_runs_that_came_after_it(self):
        for command, sent, sizes in (("run", signal.SIGTERM, ()), ("run", signal.SIGKILL, self.SIZES), ("up", signal.SIGTERM, ())):
            with self.subTest(command=command, sent=sent, sizes=sizes):
                self.reads(booted(OPEN_UDID, BUSY_UDID))
                open(self.marks, "w").close()
                program = () if command == "up" else self.PROGRAM
                front = self.waits("run", CLOSED_ID, *self.PROGRAM, says="these are running")
                first_try = self.waits(command, TASK, *sizes, *program)
                behind = self.waits("run", LAST_ID, *self.PROGRAM, says="2 runs are ahead")
                self.stopped(first_try, sent)
                again = self.start(command, TASK, *sizes, *program)
                again.stderr.readline()  # it stands in the line now
                self.shuts_down(OPEN_UDID)
                self.assertEqual(front.stdout.readline(), "started\n")
                self.shuts_down(BUSY_UDID)
                self.assertEqual(again.stdout.readline(), f"{UDID}\n" if command == "up" else "started\n")
                self.assertEqual(self.boots(), [CLOSED_UDID, UDID])
                self.assert_ends(front)
                self.assertEqual(behind.stdout.readline(), "started\n")
                self.assert_ends(again)
                self.assert_ends(behind)
                self.run_command("down", "--task", TASK)

    def test_a_wait_stopped_at_the_front_goes_first_again_though_the_next_run_had_moved_up(self):
        self.reads(booted(OPEN_UDID, BUSY_UDID))
        first_try = self.waits("run", TASK, *self.PROGRAM, says="these are running")
        behind = self.waits("run", LAST_ID, *self.PROGRAM)
        self.stopped(first_try)
        self.assertIn("these are running", behind.stderr.readline())
        again = self.start("run", TASK, *self.PROGRAM)
        self.assertEqual(again.stderr.readline(), self.PLACE_BACK)
        # The run that had moved up has stepped back once this one looks for a place.
        while "these are running" not in again.stderr.readline():
            self.assertIsNone(again.poll())
        self.shuts_down(OPEN_UDID)
        self.assertEqual(again.stdout.readline(), "started\n")
        self.assertEqual(self.boots(), [UDID])
        self.assert_ends(again)
        self.assertEqual(behind.stdout.readline(), "started\n")
        self.assert_ends(behind)

    def test_a_run_stopped_in_the_macs_line_keeps_its_place(self):
        self.reads(booted(OPEN_UDID, BUSY_UDID))
        self.env["PL_LINE_UNTIL"] = os.path.join(self.tmp.name, "let-in")
        first_try = self.waits("run", TASK, *self.SIZES, *self.PROGRAM, says="these are running")
        behind = self.waits("run", LAST_ID, *self.PROGRAM)
        self.shuts_down(OPEN_UDID)
        while "line " not in self.changes():
            self.assertIsNone(first_try.poll())
            time.sleep(0.05)
        self.reads(booted(OPEN_UDID, BUSY_UDID))
        self.stopped(first_try)
        again = self.start("run", TASK, *self.SIZES, *self.PROGRAM)
        self.assertEqual(again.stderr.readline(), self.PLACE_BACK)
        while "these are running" not in again.stderr.readline():
            self.assertIsNone(again.poll())
        open(self.env["PL_LINE_UNTIL"], "w").close()
        self.shuts_down(OPEN_UDID)
        self.assertEqual(again.stdout.readline(), "started\n")
        self.assertEqual(self.boots(), [UDID])
        self.assert_ends(again)
        self.assertEqual(behind.stdout.readline(), "started\n")
        self.assert_ends(behind)

    def test_a_run_that_comes_back_waits_for_the_boot_of_one_that_got_its_place_meanwhile(self):
        # Two that counted the same free place would run a third simulator (R15), which every test here counts.
        self.reads(booted(OPEN_UDID, BUSY_UDID))
        first_try = self.waits("run", TASK, *self.PROGRAM, says="these are running")
        boots = self.env["PL_BOOT_UNTIL"] = os.path.join(self.tmp.name, "boots")
        behind = self.waits("run", LAST_ID, *self.PROGRAM)
        del self.env["PL_BOOT_UNTIL"]
        self.stopped(first_try)
        self.assertIn("these are running", behind.stderr.readline())
        self.shuts_down(OPEN_UDID)
        while not self.boots():
            self.assertIsNone(behind.poll())
            time.sleep(0.05)
        again = self.start("run", TASK, *self.PROGRAM)
        self.assertEqual(again.stderr.readline(), self.PLACE_BACK)
        self.assertIn("1 run is ahead", again.stderr.readline())
        open(boots, "w").close()
        self.assertEqual(behind.stdout.readline(), "started\n")
        self.assertEqual(self.boots(), [LAST_UDID])
        self.shuts_down(BUSY_UDID)
        self.assertEqual(again.stdout.readline(), "started\n")
        self.assert_ends(again)
        self.assert_ends(behind)

    def test_a_stopped_wait_that_does_not_come_back_within_the_hour_loses_its_place(self):
        for minutes, order in ((59, [UDID, LAST_UDID]), (61, [LAST_UDID, UDID])):
            with self.subTest(minutes=minutes):
                self.reads(booted(OPEN_UDID, BUSY_UDID))
                open(self.marks, "w").close()
                first_try = self.waits("run", TASK, *self.PROGRAM, says="these are running")
                behind = self.waits("run", LAST_ID, *self.PROGRAM)
                place = min(self.places(), key=lambda path: int(os.path.basename(path)))
                self.stopped(first_try)
                # The next run in the line has seen the stop, which starts the hour.
                self.assertIn("these are running", behind.stderr.readline())
                then = time.time() - minutes * 60
                os.utime(place, (then, then))
                again = self.start("run", TASK, *self.PROGRAM)
                again.stderr.readline()
                first, second = (again, behind) if order[0] == UDID else (behind, again)
                while first is again and "these are running" not in again.stderr.readline():
                    self.assertIsNone(again.poll())
                self.shuts_down(OPEN_UDID)
                self.assertEqual(first.stdout.readline(), "started\n")
                self.assertEqual(self.boots(), order[:1])
                self.assert_ends(first)
                self.assertEqual(second.stdout.readline(), "started\n")
                self.assert_ends(second)

    def places(self):
        line = os.path.join(self.home, "Library", "Caches", "praiselineup", "task-simulators")
        return [os.path.join(line, name) for name in os.listdir(line) if name.isdigit()]


# Two apps on one Mac (issue #1400; docs/IOS-RUNS.md said of the scripts other apps copy: "two apps on one Mac can each
# reach" the limit of two). The limit is there for the Mac's memory, so every app's simulators count, and a run may shut
# down another app's simulator that only waits, never one in use.


class TwoApps(LineOfRuns):
    """PraiseLineup's script and the copy of an app whose simulators are DEMO-<task id>, for one home folder."""

    DEMO_ONE, DEMO_TWO = "0badc0de", "0ddba115"
    ONE_UDID, TWO_UDID = "B0A1D8E2-7C4F-4E0B-8F6A-1D2C3B4A5E60", "C1B2E9F3-8D50-4F1C-9A7B-2E3D4C5B6F71"

    def setUp(self):
        super().setUp()
        tools = os.path.join(self.tmp.name, "demo", "ios", "Tools")
        self.demo_script = self.copy_scripts(tools)
        with open(os.path.join(tools, "ios_project.sh"), "w") as f:
            f.write(settings(**OTHER_APP))
        self.env["DEMO_SIM_POLL"] = "0.1"
        self.pl_script = self.script
        self.listed = (LINE_LIST + f"    DEMO-{self.DEMO_ONE} iPhone 18 Pro ({self.ONE_UDID}) (Shutdown)\n"
                       f"    DEMO-{self.DEMO_TWO} iPhone 18 Pro ({self.TWO_UDID}) (Shutdown)\n")
        self.reads(self.listed)

    def demo(self, call, *words):
        """The same call, made by the other app's copy."""
        self.script = self.demo_script
        try:
            return call(*words)
        finally:
            self.script = self.pl_script

    def demo_run_ended(self, task, udid, seconds_ago):
        result = self.demo(self.run_command, "run", "--task", task, *self.PROGRAM_ENDS)
        self.assertEqual(result.returncode, 0, result.stderr)
        ended = time.time() - seconds_ago
        os.utime(self.waiting_record(udid), (ended, ended))
        open(self.marks, "w").close()

    def test_a_run_waits_while_two_of_any_app_run_and_takes_the_place_of_the_one_that_ends(self):
        demo = self.demo(self.start, "run", self.DEMO_ONE, *self.PROGRAM)
        self.assertEqual(demo.stdout.readline(), "started\n")
        ours = self.start("run", BUSY_ID, *self.PROGRAM)
        self.assertEqual(ours.stdout.readline(), "started\n")
        third = self.start("run", TASK, *self.PROGRAM)
        self.assertEqual(third.stderr.readline(),
                         "waiting in line: no run is ahead, but at most 2 task simulators run at once on this Mac, and these are running: "
                         f"PL-{BUSY_ID} iPhone 18 Pro, DEMO-{self.DEMO_ONE} iPhone 18 Pro\n")
        self.assertEqual(self.boots(), [self.ONE_UDID, BUSY_UDID])
        self.assert_ends(demo)
        self.assertEqual(third.stdout.readline(), "started\n")
        self.assertEqual(self.shutdowns(), [self.ONE_UDID])
        self.assert_ends(ours)
        self.assert_ends(third)

    def test_runs_of_two_apps_wait_in_one_line(self):
        # With a line for each app, the first of both would see the same free place and take it.
        self.reads(self.listed.replace(LINE_LIST, booted(OPEN_UDID, BUSY_UDID)))
        # Its first command on this Mac makes the other app's copy count PraiseLineup's simulators.
        self.assertEqual(self.run_command("up", "--task", BUSY_ID).returncode, 0)
        front = self.demo(self.start, "run", self.DEMO_ONE, *self.PROGRAM)
        self.assertIn("these are running", front.stderr.readline())
        behind = self.start("run", TASK, *self.PROGRAM)
        self.assertEqual(behind.stderr.readline(), "waiting in line: 1 run is ahead\n")
        self.shuts_down(OPEN_UDID)
        self.assertEqual(front.stdout.readline(), "started\n")
        self.assertIn(f"DEMO-{self.DEMO_ONE} iPhone 18 Pro", behind.stderr.readline())
        self.assertEqual(self.boots(), [self.ONE_UDID])
        self.assert_ends(front)
        self.assertEqual(behind.stdout.readline(), "started\n")
        self.assert_ends(behind)

    def test_a_run_makes_room_with_another_apps_waiting_simulator_and_never_with_one_in_use(self):
        test_on_one = [(70001, "xcodebuild", f"xcodebuild -destination id={self.ONE_UDID} test")]
        for in_use, processes in (("a test runs on it", test_on_one), ("up booted it", [])):
            with self.subTest(in_use):
                self.reads(self.listed)
                self.runs([])
                if processes:
                    self.demo_run_ended(self.DEMO_ONE, self.ONE_UDID, 120)
                else:
                    self.assertEqual(self.demo(self.run_command, "up", "--task", self.DEMO_ONE).returncode, 0)
                # It ended last, so the other one would go first if it counted as waiting.
                self.demo_run_ended(self.DEMO_TWO, self.TWO_UDID, 0)
                self.runs(processes)
                result = self.run_command("run", "--task", TASK, *self.PROGRAM_ENDS)
                self.assertEqual(result.returncode, 0, result.stderr)
                self.assertEqual((self.shutdowns(), self.boots()), ([self.TWO_UDID], [UDID]))

    def test_another_apps_simulator_that_waited_ten_minutes_is_shut_down(self):
        self.demo_run_ended(self.DEMO_TWO, self.TWO_UDID, 9 * 60)
        self.demo_run_ended(self.DEMO_ONE, self.ONE_UDID, 10 * 60 + 1)
        self.assertEqual(self.run_command("expire").returncode, 0)
        self.assertEqual(self.shutdowns(), [self.ONE_UDID])

    def test_another_apps_running_simulator_the_list_left_out_keeps_its_place(self):
        self.assertEqual(self.demo(self.run_command, "up", "--task", self.DEMO_ONE).returncode, 0)
        self.assertEqual(self.run_command("up", "--task", BUSY_ID).returncode, 0)
        self.record(self.ONE_UDID, f"DEMO-{self.DEMO_ONE} iPhone 18 Pro", 3)
        with open(self.list_file) as f:
            self.reads("".join(line for line in f if self.ONE_UDID not in line))
        waiting = self.start("up", TASK)
        self.assertIn(f"DEMO-{self.DEMO_ONE} iPhone 18 Pro", waiting.stderr.readline())


if __name__ == "__main__":
    unittest.main()
