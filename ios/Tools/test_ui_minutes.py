#!/usr/bin/env python3
"""Tests for ui_minutes.py, the limit on one change's UI test minutes, and for task_simulator.sh run, which holds a change to it.

Intent (issue #1298, approved 24 December 2026): a change's UI and speed tests stop at 150 minutes and the rest waits for the full
run, its report lists what waits, a hung test stops after 10 minutes, and the full run says when its UI tests take over 10 percent
longer. The first test list of issue #1264 has to be refused and the shorter one that replaced it let through; both are in
ui_times_december_23.tsv with their seconds of that night.

The rule the bounded check holds the real tally to: a run is let in exactly when the minutes of the change's other runs and its own
planned ones come to at most 150, in whatever order runs start, end and are killed.

The rule a second bounded check holds a run to: a stop sent to it at any moment, also right as its tests start, ends the tests and
counts the minutes they took (issue #1597). Before, one that came between xcodebuild's start and the line that took over the signals
ended only the program that counts, on a busy Mac now and then: xcodebuild went on, and the run was counted with its plan.

Log lines are copied from the full run of 26 December 2026. Run with: python3 ios/Tools/test_ui_minutes.py
"""

import contextlib
import io
import itertools
import json
import os
import shutil
import signal
import subprocess
import sys
import tempfile
import threading
import time
import unittest

import test_task_simulator as simulators
import ui_minutes

TOOLS = os.path.dirname(os.path.abspath(__file__))
DECEMBER_23 = os.path.join(TOOLS, "ui_times_december_23.tsv")
# The test the scratch change edits.
EDITED = "SongTagsUITests/testATagAddedInTheEditorFiltersTheLibrary"

LOG = """Test Case '-[PraiseLineupUITests.SongTagsUITests testATagAddedInTheEditorFiltersAddFromLibrary]' started.
Test Case '-[PraiseLineupUITests.SongTagsUITests testATagAddedInTheEditorFiltersAddFromLibrary]' passed (46.637 seconds).
Test Case '-[PraiseLineupUITests.SongTagsUITests testATagAddedInTheEditorFiltersTheLibrary]' started.
Test Case '-[PraiseLineupUITests.SongTagsUITests testATagAddedInTheEditorFiltersTheLibrary]' passed (36.705 seconds).
"""


def december_23():
    """{test: (iPhone seconds, iPad seconds, whether it is on the shorter list)}"""
    rows = {}
    with open(DECEMBER_23, encoding="utf-8") as f:
        for line in f:
            if not line.startswith("#"):
                name, iphone, ipad, new = (line.rstrip("\n").split("\t") + [""])[:4]
                rows[name] = (*(0 if s == "-" else int(s) for s in (iphone, ipad)), new == "new")
    return rows


def suites(tests):
    return list(dict.fromkeys(t.split("/")[0] for t in tests))


def xcodebuild(names, *extra):
    """The command the ios-tests skill gives, for these suites or tests."""
    return ["xcodebuild", "-project", "ios/PraiseLineup.xcodeproj", "-scheme", "PraiseLineup", "-jobs", "4", "-destination",
            "platform=iOS Simulator,id={udid}", *(f"-only-testing:PraiseLineupUITests/{n}" for n in names), *extra, "test"]


def working_copy(root):
    """A scratch working copy with the tests of December 23 and their saved times, on a branch that edits one of them."""
    folder = os.path.join(root, "ios", "PraiseLineupUITests")
    os.makedirs(folder)
    os.makedirs(os.path.join(root, "ios", "Tools"), exist_ok=True)
    rows = december_23()
    with open(os.path.join(folder, "UITestCase.swift"), "w", encoding="utf-8") as f:
        f.write("import XCTest\n\nclass UITestCase: XCTestCase {}\n")
    for owner in suites(rows):
        tests = "".join(f"    func {t.split('/')[1]}() throws {{ try launch(LaunchScenario()) }}\n" for t in rows if t.startswith(owner + "/"))
        with open(os.path.join(folder, owner + ".swift"), "w", encoding="utf-8") as f:
            f.write(f"import XCTest\n\nfinal class {owner}: UITestCase {{\n{tests}}}\n")
    with open(os.path.join(root, ui_minutes.TIMES), "w", encoding="utf-8") as f:
        f.write("# scratch\nfull run\t11785\t9470\n")
        f.writelines(f"{t}\t{a or '-'}\t{b or '-'}\t{'slow' if max(a, b) > 60 else ''}\n" for t, (a, b, _) in rows.items())

    def git(*words):
        subprocess.run(["git", "-c", "user.name=Test", "-c", "user.email=test@example.invalid", "-c", "commit.gpgsign=false", "-C", root, *words],
                       check=True, capture_output=True)
    git("init", "--quiet", "-b", "main")
    git("add", "-A")
    git("commit", "--quiet", "-m", "main")
    git("update-ref", "refs/remotes/origin/main", "HEAD")
    path = os.path.join(folder, EDITED.split("/")[0] + ".swift")
    with open(path, encoding="utf-8") as f:
        text = f.read()
    name = EDITED.split("/")[1]
    with open(path, "w", encoding="utf-8") as f:
        f.write(text.replace(f"{name}() throws {{ ", f"{name}() throws {{ waitUntilIdle(); "))


# Runs ui_minutes.py's own command as limited/xcodebuild does, and sends one stop: right before the step with this number, or once it
# waits for its tests when it has fewer steps. A step is a line of the functions that count the run and start its xcodebuild, Python's
# own Popen included, the first time it comes to it.
STOPPED_AT = """
import os, signal, subprocess, sys
tools, step, number, group = sys.argv[1], *map(int, sys.argv[2:5])
sys.path.insert(0, tools)
import ui_minutes
run, popen = ui_minutes.run.__code__, subprocess.Popen
counts = {ui_minutes.Tally.ask.__code__, ui_minutes.Tally.held.__wrapped__.__code__}
seen = set()

def stop(name):
    sys.settrace(None)
    with open(os.environ["PL_STEP"], "w") as f:
        f.write(name)
    os.kill(0 if group else os.getpid(), number)

def follow(frame, event, _):
    code, caller = frame.f_code, frame.f_back
    if code is popen.wait.__code__ and caller.f_code is run:
        return stop("waits for its tests")
    if code is run or code in counts or code is popen._execute_child.__code__ and caller.f_back.f_code is run:
        line = f"{code.co_name}, line {frame.f_lineno}"
        if event == "line" and line not in seen:
            seen.add(line)
            if len(seen) > step:
                return stop(line)
        return follow

sys.settrace(follow)
sys.exit(ui_minutes.main(sys.argv[5:]))
"""


def end_group(pgid):
    """Ends what a failing test left running, the stand-in for xcodebuild included."""
    # macOS refuses with PermissionError when all of the group ended and none was waited for.
    with contextlib.suppress(ProcessLookupError, PermissionError):
        os.killpg(pgid, signal.SIGKILL)


class Clock:
    """Seconds that pass only when a test says so, and the processes alive in it."""

    def __init__(self):
        self.now, self.alive = 1_798_000_000.0, set()

    def __call__(self):
        return self.now

    def born(self, pid):
        return "Sun Dec 27 08:32:11 2026" if pid in self.alive else ""


class ScratchChange(unittest.TestCase):
    """A change in a scratch working copy, whose time and processes are the test's own."""

    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.root = os.path.join(self.tmp.name, "copy")
        working_copy(self.root)
        self.clock = Clock()
        real = ui_minutes.tally

        def tally(root):
            change = real(root)
            change.clock, change.born = self.clock, self.clock.born
            return change
        ui_minutes.tally = tally
        self.addCleanup(setattr, ui_minutes, "tally", real)

    def asks(self, device, program, pid=None):
        said = io.StringIO()
        with contextlib.redirect_stderr(said):
            run_id = ui_minutes.ask(self.root, device, program, pid)
        return run_id, said.getvalue()

    def runs(self, device, program, minutes):
        """Lets the program run for this long and end."""
        self.clock.alive.add(4711)
        run_id, said = self.asks(device, program, 4711)
        self.assertTrue(run_id, said)
        self.clock.now += minutes * 60
        ui_minutes.tally(self.root).end(run_id)
        return said

    def report(self):
        out = io.StringIO()
        with contextlib.redirect_stdout(out):
            self.assertEqual(ui_minutes.main(["report"], self.root), 0)
        return out.getvalue()


class TheListsOfIssue1264(ScratchChange):
    def test_the_first_list_is_refused_after_150_minutes_and_names_what_still_fits_and_what_is_left(self):
        rows = december_23()
        whole = xcodebuild(suites(rows))
        # 5590 s of tests on the iPhone and a build of 120 s: 95.2 minutes.
        said = self.runs("iphone", whole, 95)
        self.assertIn("This run plans 130 tests on the iPhone, 96 min with its build; this change has used 0 of its 150.", said)
        self.clock.alive.add(4712)
        run_id, said = self.asks("ipad", whole, 4712)
        self.assertIsNone(run_id)
        self.assertIn("refused. This run plans", said)
        self.assertIn("this change has used 95 of its 150", said)
        fits = [line.strip().split("/", 1)[1] for line in said.splitlines() if "-only-testing:" in line]
        self.assertEqual(fits[0], EDITED, "the test this change edits does not come first")
        fitting = {t for t in rows if t in fits or t.split("/")[0] in fits}
        seconds = sum(rows[t][1] for t in fitting)
        self.assertLessEqual(seconds + 120, (150 - 95) * 60)
        self.assertGreater(seconds + 120, (150 - 95) * 60 - 60, "a minute or more of the limit is left unused")
        # The part that fits is let in, and the report leaves the rest to the full run.
        self.runs("ipad", xcodebuild(fits), 54)
        report = self.report()
        self.assertIn("spent 149 of 150. Left to the full run: ", report)
        self.assertIn(f"{sum(1 for t in rows if rows[t][1]) - len([t for t in fitting if rows[t][1]])} tests on the iPad", report)
        self.assertNotIn(EDITED, report)

    def test_the_list_that_replaced_it_is_let_through_on_both_devices(self):
        short = [t for t, row in december_23().items() if row[2]]
        self.assertEqual(len(short), 37)
        # 767 and 991 s of tests, each with a build of 120 s.
        self.assertIn("15 min with its build", self.runs("iphone", xcodebuild(short), 15))
        self.assertIn("19 min with its build", self.runs("ipad", xcodebuild(short), 19))
        self.assertEqual(self.report(), "UI test minutes: planned 34, spent 34 of 150. Left to the full run: none.\n")


class WhatARunPlans(ScratchChange):
    def test_repeats_count_each_time_and_a_run_of_built_tests_counts_no_build(self):
        _, said = self.asks("iphone", xcodebuild([EDITED], "-test-iterations", "3"), 1)
        self.assertIn("plans 1 test on the iPhone, 4 min with its build", said)  # 3 x 39 s and 120 s
        built = [w for w in xcodebuild([EDITED]) if w != "test"] + ["test-without-building"]
        self.assertIn("plans 1 test on the iPhone, 1 min;", self.asks("iphone", built, 1)[1])

    def test_a_test_with_no_saved_time_counts_as_a_minute_and_is_named(self):
        with open(os.path.join(self.root, "ios/PraiseLineupUITests/NewUITests.swift"), "w") as f:
            f.write("import XCTest\n\nfinal class NewUITests: UITestCase {\n    func testANewScreen() {}\n    func testAnotherOne() {}\n}\n")
        _, said = self.asks("ipad", xcodebuild(["NewUITests"]), 1)
        self.assertIn("no saved time, so counted as 60 s each: NewUITests/testANewScreen, NewUITests/testAnotherOne", said)
        self.assertIn("plans 2 tests on the iPad, 4 min with its build", said)

    def test_a_scheme_with_no_tests_named_counts_all_ui_tests_and_unit_tests_and_builds_count_none(self):
        self.assertIn("refused", self.asks("iphone", xcodebuild(suites(december_23()), "-test-iterations", "2"))[1])
        self.assertIn("130 tests on the iPhone", self.asks("iphone", xcodebuild([]), 1)[1])
        for program in (["xcodebuild", "-scheme", "PraiseLineup", "-only-testing:PraiseLineupTests", "test"],
                        ["xcodebuild", "-scheme", "PraiseLineup", "-skip-testing:PraiseLineupUITests", "test"],
                        ["xcodebuild", "-scheme", "PraiseLineup", "-only-testing:PraiseLineupUITests", "build-for-testing"],
                        ["sh", "ios/Tools/hot_reload.sh", "start"]):
            with self.subTest(program=program):
                self.assertEqual(self.asks("iphone", program, 1), (0, ""))

    def test_another_changes_tally_in_a_reused_git_folder_starts_again(self):
        """Infinitary moves a finished task's working copy to a new task, and its git folder keeps the file."""
        self.runs("iphone", xcodebuild([EDITED]), 140)
        moved = self.root + "-next"
        os.rename(self.root, moved)
        self.root = moved
        self.assertIn("used 0 of its 150", self.asks("iphone", xcodebuild([EDITED]), 1)[1])


class TheRuleInEveryOrder(unittest.TestCase):
    """Every order of up to five steps: a run of 40, 75 or 111 planned minutes asks, the oldest or newest going run ends or is
    killed, or 50 minutes pass. After each, the real tally's answer is held to the rule, whose minutes the test adds up itself."""

    DEPTH = 5
    PLANS = (40, 75, 111)

    def test_a_run_is_let_in_exactly_when_all_runs_and_its_own_plan_come_to_at_most_150_minutes(self):
        with tempfile.TemporaryDirectory() as folder:
            self.path = os.path.join(folder, "tally.json")
            self.asked = self.let_in = self.refused = 0
            self.explore([], 0, ())
        # Both answers came up often, so neither side of the limit went untried.
        self.assertGreater(self.refused, 500)
        self.assertGreater(self.let_in, 500)

    def tally(self, runs, now):
        clock = Clock()
        clock.now += now * 60
        clock.alive = {run["pid"] for run in runs if run["end"] == "going"}
        return ui_minutes.Tally(self.path, "/copy", clock, clock.born)

    @staticmethod
    def minutes(runs, now):
        """The rule's words: a run that ended took what it took, a going one takes at least its plan, a killed one its plan."""
        total = 0
        for run in runs:
            if run["end"] == "killed":
                total += run["plan"]
            elif run["end"] == "going":
                total += max(run["plan"], now - run["began"])
            else:
                total += run["end"] - run["began"]
        return total

    def explore(self, runs, now, steps):
        if len(steps) == self.DEPTH:
            return
        saved = None
        if os.path.exists(self.path):
            with open(self.path) as f:
                saved = f.read()
        going = [i for i, run in enumerate(runs) if run["end"] == "going"]
        moves = [("ask", plan) for plan in self.PLANS] + [("wait", 50)]
        moves += [(what, i) for what in ("end", "kill") for i in dict.fromkeys(going[:1] + going[-1:])]
        for what, value in moves:
            after, later = [dict(run) for run in runs], now
            if what == "ask":
                self.asked += 1
                pid = 1000 + self.asked
                fits = self.minutes(runs, now) + value <= 150
                change = self.tally(runs + [{"pid": pid, "end": "going"}], now)
                run_id, _ = change.ask("iphone", ["SongTagsUITests/testATag"], value * 60, pid)
                self.assertEqual(run_id is not None, fits, (*steps, (what, value)))
                if fits:
                    self.let_in += 1
                    after.append({"id": run_id, "pid": pid, "plan": value, "began": now, "end": "going"})
                else:
                    self.refused += 1
            elif what == "wait":
                later += value
            elif what == "end":
                self.tally(runs, now).end(runs[value]["id"])
                after[value]["end"] = now
            else:
                after[value]["end"] = "killed"
            self.explore(after, later, (*steps, (what, value)))
            if saved is None:
                with contextlib.suppress(FileNotFoundError):
                    os.remove(self.path)
            else:
                with open(self.path, "w") as f:
                    f.write(saved)

    def test_a_run_that_asks_while_another_is_let_in_waits_and_counts_it(self):
        with tempfile.TemporaryDirectory() as folder:
            clock = Clock()
            clock.alive = {1, 2}
            first, second = (ui_minutes.Tally(os.path.join(folder, "tally.json"), "/copy", clock, clock.born) for _ in range(2))
            answered, answer = threading.Event(), []

            def ask():
                answer.append(second.ask("ipad", ["SongTagsUITests/testATag"], 60 * 60, 2))
                answered.set()
            other = threading.Thread(target=ask)
            with first.held() as data:
                other.start()
                self.assertFalse(answered.wait(0.5), "it answered while the other run was being let in")
                data["runs"].append({"id": "1", "device": "iphone", "tests": 1, "planned": 100 * 60, "since": clock.now, "spent": None,
                                     "pid": 1, "born": clock.born(1)})
            other.join()
            self.assertEqual(answer, [(None, 100 * 60)])


class SavedTimes(ScratchChange):
    def log(self, name, text):
        path = os.path.join(self.tmp.name, name)
        with open(path, "w") as f:
            f.write(text)
        return path

    def test_save_takes_the_middle_of_a_tests_passes_and_keeps_the_rest_of_its_row(self):
        again = LOG.replace("36.705", "50.1").replace("(46.637", "(61.2").replace("AddFromLibrary]' passed", "AddFromLibrary]' failed")
        alone = "\n".join(LOG.replace("36.705", "38.02").splitlines()[2:])
        logs = [self.log("one.log", LOG), self.log("two.log", again), self.log("three.log", alone)]
        with contextlib.redirect_stdout(io.StringIO()):
            self.assertEqual(ui_minutes.main(["save", "ipad", *logs], self.root), 0)
        times = ui_minutes.read_times(os.path.join(self.root, ui_minutes.TIMES))
        self.assertEqual(times[EDITED][0], {"iphone": 39, "ipad": 39})  # 36.705, 38.02 and 50.1
        self.assertEqual(times["SongTagsUITests/testATagAddedInTheEditorFiltersAddFromLibrary"][0], {"iphone": 45, "ipad": 47})  # not the failed 61.2
        self.assertEqual(times["full run"][0], {"iphone": 11785, "ipad": 9470})
        self.assertEqual(times["LineupServerGroupUITests/testAnEditMadeAfterTheAppsTimeoutReachesTheOneChurchSong"][:2],
                         ({"iphone": 117, "ipad": 117}, "slow"))

    def test_the_full_run_reports_a_device_whose_ui_tests_took_over_10_percent_longer(self):
        """The saved full run is 9470 s on the iPad, so 10 percent over it is 10417 s."""
        for seconds, line in (("10333.6", ""), ("10334.6", "UI tests on the iPad took 174 min, 10 percent more than the saved 158 min")):
            with self.subTest(seconds=seconds):
                folder = os.path.join(self.tmp.name, "run-" + seconds)
                os.mkdir(folder)
                # Two passes of one stage: the second is the local server suites', 46.637 and 36.705 s.
                with open(os.path.join(folder, "ui-ipad.log"), "w") as f:
                    f.write(LOG.splitlines()[1].replace("46.637", seconds) + "\n")
                with open(os.path.join(folder, "ui-ipad-server.log"), "w") as f:
                    f.write(LOG)
                with open(os.path.join(folder, "ui-iphone.log"), "w") as f:
                    f.write(LOG)
                out = io.StringIO()
                with contextlib.redirect_stdout(out):
                    ui_minutes.main(["grown", folder], self.root)
                self.assertEqual(out.getvalue().strip()[:len(line)] if line else out.getvalue(), line)
                self.assertNotIn("iPhone", out.getvalue())


class RunsThroughTheSimulatorScript(simulators.TaskWorkingCopy):
    """task_simulator.sh run in the same scratch working copy, with stand-ins for xcodebuild, simctl and the Mac's line."""

    def setUp(self):
        super().setUp()
        tools = os.path.dirname(self.script)
        self.root = os.path.dirname(os.path.dirname(tools))
        working_copy(self.root)
        for name in ("ui_minutes.py", "nightly_rerun.py", "slow_tests.py", "sanitizer_crash.py"):
            shutil.copy(os.path.join(TOOLS, name), tools)
        shutil.copytree(os.path.join(TOOLS, "limited"), os.path.join(tools, "limited"))
        self.reads(simulators.LIST_BOOTED)

    def used(self, minutes):
        """Notes a run of this change that took so long."""
        change = ui_minutes.tally(self.root)
        run_id, _ = change.ask("iphone", [EDITED], 0, os.getpid())
        with change.held() as data:
            data["runs"][-1]["since"] -= minutes * 60
        change.end(run_id)

    def tallied(self):
        with open(ui_minutes.tally(self.root).path) as f:
            return json.load(f)["runs"]

    def started_tests(self):
        return [line for line in self.changes().splitlines() if line.startswith("xcodebuild ")]

    def script_of_a_change(self):
        path = os.path.join(self.tmp.name, "part.sh")
        with open(path, "w") as f:
            f.write(f'xcodebuild -scheme PraiseLineup -destination "platform=iOS Simulator,id=$1" -only-testing:PraiseLineupUITests/{EDITED} test\n')
        return path

    def test_a_ui_run_is_counted_and_stops_a_hung_test_also_from_a_script_and_in_the_macs_line(self):
        stop = "-test-timeouts-enabled YES -default-test-execution-time-allowance 600"
        for options, program in (([], xcodebuild([EDITED])), ([], ["sh", self.script_of_a_change(), "{udid}"]),
                                 (["--processors", "4", "--memory-mib", "6000"], xcodebuild([EDITED]))):
            with self.subTest(options=options, program=program[0]):
                before = len(self.started_tests())
                result = self.run_script("run", *options, "--", *program)
                self.assertEqual(result.returncode, 0, result.stderr)
                started = self.started_tests()[before:]
                self.assertEqual(len(started), 1)
                self.assertTrue(started[0].startswith(f"xcodebuild {stop} "), started[0])
                self.assertIn(f"id={simulators.UDID}", started[0])
        runs = self.tallied()
        self.assertEqual([(r["planned"], r["spent"] is not None) for r in runs], [(39 + 120, True)] * 3)

    def test_unit_tests_run_as_before_and_count_nothing(self):
        result = self.run_script("run", "--no-udid", "--", "xcodebuild", "-scheme", "PraiseLineup", "-only-testing:PraiseLineupTests", "test")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(self.started_tests(), ["xcodebuild -scheme PraiseLineup -only-testing:PraiseLineupTests test"])
        self.assertFalse(os.path.exists(ui_minutes.tally(self.root).path))

    def test_a_run_over_the_limit_is_refused_before_it_waits_for_anything(self):
        self.used(147.5)
        result = self.run_script("run", "--processors", "4", "--memory-mib", "6000", "--", *xcodebuild([EDITED]))
        self.assertEqual(result.returncode, 3, result.stderr)
        self.assertIn("refused. This run plans 1 test on the iPhone, 3 min with its build; this change has used 148 of its 150.", result.stderr)
        self.assertEqual(self.changes(), "", "a refused run waited in a line or touched a simulator")

    def test_a_script_whose_tests_go_over_the_limit_never_starts_them(self):
        self.used(147.5)
        result = self.run_script("run", "--device", "iPhone 18 Pro", "--", "sh", self.script_of_a_change(), "{udid}")
        self.assertEqual(result.returncode, 3, result.stderr)
        self.assertIn("refused. This run plans 1 test on the iPhone", result.stderr)
        self.assertEqual(self.started_tests(), [])

    def going(self, program):
        """The program through limited/xcodebuild, once its tests go; they go on until a stop reaches them."""
        self.env["PATH"] = os.path.join(self.root, "ios/Tools/limited") + os.pathsep + self.env["PATH"]
        self.env["task_simulator_device"] = "iPhone 18 Pro"
        self.goes_on_until_stopped()
        run = subprocess.Popen(program, env=self.env, stderr=subprocess.DEVNULL, start_new_session=True)
        self.addCleanup(end_group, run.pid)
        for _ in itertools.takewhile(lambda _: not self.started_tests(), itertools.count()):
            self.assertIsNone(run.poll(), "it ended before its tests started")
        return run

    def goes_on_until_stopped(self):
        """Makes the stand-in for xcodebuild one that notes the stop that ends it, and ends by itself when this file was killed."""
        traps = "".join(f"trap 'echo \"stopped\" >> \"$PL_MARKS\"; exit {128 + number}' {number:d}\n" for number in ui_minutes.STOPS)
        with open(os.path.join(self.tmp.name, "bin", "xcodebuild"), "w") as f:
            f.write(f'#!/bin/sh\n{traps}echo "xcodebuild going" >> "$PL_MARKS"\n'
                    "i=0; while [ $i -lt 1200 ]; do sleep 0.1; i=$((i + 1)); done\n")

    def test_a_stopped_run_passes_the_stop_on_and_counts_what_it_took(self):
        run = self.going(xcodebuild([EDITED]))
        run.send_signal(signal.SIGTERM)
        self.assertEqual(run.wait(timeout=20), 143)
        self.assertIn("stopped", self.changes())
        self.assertIsNotNone(self.tallied()[0]["spent"])

    def test_a_stop_ends_unit_tests_too(self):
        run = self.going(["xcodebuild", "-scheme", "PraiseLineup", "-only-testing:PraiseLineupTests", "test"])
        run.send_signal(signal.SIGTERM)
        self.assertEqual(run.wait(timeout=20), 143)
        self.assertIn("stopped", self.changes())

    # kill reaches the one program it names; a closed terminal and Control-C reach every program of the run.

    def test_a_kill_at_any_step_of_a_run_ends_its_tests_and_counts_what_they_took(self):
        self.holds_at_every_step(signal.SIGTERM, group=False)

    def test_a_closed_terminal_at_any_step_of_a_run_ends_its_tests_and_counts_what_they_took(self):
        self.holds_at_every_step(signal.SIGHUP, group=True)

    def test_control_c_at_any_step_of_a_run_ends_its_tests_and_counts_what_they_took(self):
        self.holds_at_every_step(signal.SIGINT, group=True)

    def holds_at_every_step(self, number, group):
        self.goes_on_until_stopped()
        self.env["PL_STEP"] = os.path.join(self.tmp.name, "step.txt")
        step = ""
        for steps in itertools.takewhile(lambda _: step != "waits for its tests", itertools.count()):
            step, wrong = self.stopped_at(steps, number, group)
            with self.subTest(step=step):
                self.assertEqual(wrong, [])
        # The steps that start xcodebuild were among them, not only those before it.
        self.assertGreater(steps, 50)

    def test_a_stop_while_git_looks_up_the_tally_does_not_lose_the_count(self):
        """A second Control-C reaches the git that ui_minutes.py runs once the tests have ended, as the first does the one before them."""
        self.goes_on_until_stopped()
        with open(os.path.join(self.tmp.name, "bin", "git"), "w") as f:
            f.write(f'#!/bin/sh\ncase "$*" in *--git-path*) echo "git stopped" >> "$PL_MARKS"; kill -s "$PL_GIT_STOP" 0 ;; esac\n'
                    f'exec "{shutil.which("git")}" "$@"\n')
        os.chmod(f.name, 0o755)
        for count, number in enumerate(ui_minutes.STOPS, 1):
            with self.subTest(stop=number.name):
                self.env["PL_GIT_STOP"] = number.name.removeprefix("SIG")
                run = self.ended([os.path.join(self.root, "ios/Tools/ui_minutes.py")], xcodebuild([EDITED]))
                self.assertEqual(run.returncode, 128 + number)
                self.assertEqual(self.changes().count("git stopped"), 2 * count, "no stop came while git ran before and after the tests")
                self.assertIsNotNone(self.tallied()[-1]["spent"])

    def ended(self, python, program):
        """A ui_minutes.py run that ended, in a process group of its own, whose Control-C counts also when this file runs in the
        background. One that goes on is ended here: by the time of a cleanup, its id could be another program's."""
        run = subprocess.Popen([sys.executable, "-I", *python, "run", "--device", "iPhone 18 Pro", "--", *program], env=self.env,
                               stderr=subprocess.DEVNULL, start_new_session=True,
                               preexec_fn=lambda: signal.signal(signal.SIGINT, signal.SIG_DFL))
        try:
            run.wait(timeout=60)
        except subprocess.TimeoutExpired:
            end_group(run.pid)
            raise
        return run

    def stopped_at(self, steps, number, group):
        """Stops a new run at that step, and gives the step's name and what did not go by the rule."""
        with contextlib.suppress(FileNotFoundError):
            os.remove(ui_minutes.tally(self.root).path)
        began, wrong = time.time(), []
        run = self.ended(["-c", STOPPED_AT, os.path.dirname(self.script), str(steps), str(int(number)), str(int(group))], xcodebuild([EDITED]))
        if run.returncode not in (-number, 128 + number):
            wrong.append(f"it ended with {run.returncode}")
        took = time.time() - began
        if not self.ends(run.pid):
            wrong.append("its tests go on")
            end_group(run.pid)
        with open(self.env["PL_STEP"]) as f:
            step = f.read()
        # The plan of this run is 159 s. One stopped before it is counted has no row, and starts no tests.
        runs = self.tallied() if os.path.exists(ui_minutes.tally(self.root).path) else []
        wrong += [f"it counts {r['spent']} s of {took}" for r in runs if r["spent"] is None or r["spent"] > took]
        if not runs and not step.startswith(("run", "ask", "held")):
            wrong.append("it is not counted")
        return step, wrong

    @staticmethod
    def ends(pgid):
        """Whether all of a process group ends within 5 seconds: launchd takes a moment to clear a program whose parent has gone."""
        limit = time.monotonic() + 5
        while time.monotonic() < limit:
            try:
                os.killpg(pgid, 0)
            except (ProcessLookupError, PermissionError):  # macOS refuses a signal to a group whose programs have all ended
                return True
            time.sleep(0.02)
        return False


if __name__ == "__main__":
    # The classes this file imports have tests of their own, which test_task_simulator.py runs.
    unittest.main()
