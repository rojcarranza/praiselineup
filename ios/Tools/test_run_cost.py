#!/usr/bin/env python3
"""Checks run_cost.py, which says what an iOS run costs: it must put every process of a simulator under that simulator,
count the Mac's build tools and what they start, count only the processor time used between readings, and add up
footprints rather than resident sizes (PL-56's ask for a sampler the next iOS app can size its runs with).

The rule a bounded check holds it to: a stop sent to it before its program has started, or as it starts, ends the measurement, and
the program never starts or is ended with it (issue #1778). Before, one that came in the first reading was passed on to nobody.

The readings are lines of ps and top taken on a Mac with a booted simulator while two builds ran, with the user's folder
renamed to /Users/dev and long command lines cut.
Run with: python3 ios/Tools/test_run_cost.py"""
import concurrent.futures
import os
import signal
import subprocess
import sys
import tempfile
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import run_cost

RUNTIME = ("/private/var/run/com.apple.security.cryptexd/mnt/com.apple.iPhoneOS.SimulatorRuntime-v24.3.64.0.6rIKzp"
           "/Library/Developer/CoreSimulator/Profiles/Runtimes/iOS 27.3.simruntime/Contents/Resources/RuntimeRoot")
TOOLCHAIN = "/Applications/Xcode.app/Contents/Developer/Toolchains/XcodeDefault.xctoolchain/usr/bin"
RENDER = ("/Library/Developer/PrivateFrameworks/CoreSimulator.framework/Versions/A/Resources/SimRenderingServices"
          ".simdeviceio/Contents/XPCServices/SimRenderServer.xpc/Contents/MacOS/SimRenderServer")
HUB = "/Applications/Xcode.app/Contents/SharedFrameworks/DVTInstrumentsFoundation.framework/Resources/DTServiceHub"
XCODEBUILD = "/Applications/Xcode.app/Contents/Developer/usr/bin/xcodebuild"
SIMULATOR = "1F2384B0-EDDC-4F31-A084-D21D02FEC304"

NAMES = f"""
    1 /sbin/launchd
 3269 /etc/profiles/per-user/dev/bin/python3
 3335 {TOOLCHAIN}/swift-build
76132 {RENDER}
76164 launchd_sim
76181 {RUNTIME}/System/Library/CoreServices/SpringBoard.app/SpringBoard
93396 {XCODEBUILD}
93607 {HUB}
"""


def table(python, swift, xcodebuild):
    return f"""
    1     0  13:46.75 /sbin/launchd
 3269  3254   {python} /etc/profiles/per-user/dev/bin/python3 ios/Tools/run_cost.py -- swift build
 3335  3269   {swift} {TOOLCHAIN}/swift-build --build-tests --package-path ios/Packages/Domain
76132     1   0:01.15 {RENDER}
76164     1   0:05.71 launchd_sim /Users/dev/Library/Developer/CoreSimulator/Devices/{SIMULATOR}/data/var/run/launchd_bootstrap.plist
76181 76164   0:08.38 {RUNTIME}/System/Library/CoreServices/SpringBoard.app/SpringBoard
93396 45568   {xcodebuild} {XCODEBUILD} -project ios/PraiseLineup.xcodeproj -scheme PraiseLineup
93607 93396   0:00.15 {HUB}
"""


FIRST = table("0:00.06", "0:02.19", "1:07.36")
SECOND = table("0:00.07", "0:02.23", "1:07.40")
TOP = """PID    MEM
93607  3840K
93396  189M
76181  67M
76164  17M
76132  118M
1      34M
"""

# Runs run_cost.py's own command and sends one stop: right before the step with this number, or once it waits for its program when it
# has fewer steps. A step is a line of run_cost.py's start and of Python's own Popen for the program, the first time it comes to it.
# It writes how many steps it took to the file in RUN_COST_STEPS.
STOPPED_AT = """
import os, subprocess, sys, time
tools, step, number, group = sys.argv[1], *map(int, sys.argv[2:5])
sys.path.insert(0, tools)
import run_cost
seen, sleep, starts = set(), time.sleep, subprocess.Popen._execute_child.__code__

def stop():
    sys.settrace(None)
    time.sleep = sleep
    with open(os.environ["RUN_COST_STEPS"], "w") as f:
        f.write(str(len(seen)))
    os.kill(0 if group else os.getpid(), number)

def waits(seconds):
    stop()
    sleep(seconds)

def follow(frame, event, _):
    code = frame.f_code
    ours = code.co_filename == run_cost.__file__ and code.co_name in ("main", "read", "read_processes", "output")
    if ours or code is starts and frame.f_back.f_back.f_code is run_cost.main.__code__:
        line = (code.co_name, frame.f_lineno)
        if event == "line" and line not in seen:
            if len(seen) == step:
                return stop()
            seen.add(line)
        return follow

time.sleep = waits
sys.settrace(follow)
sys.exit(run_cost.main(sys.argv[5:]))
"""


class RunCostTests(unittest.TestCase):
    def test_processes_are_grouped_by_what_started_them(self):
        groups = run_cost.classify(run_cost.parse(FIRST, NAMES))
        self.assertEqual(groups, {
            1: "other", 3269: "other", 3335: "build", 93396: "build", 93607: "build",
            76132: "simhost", 76164: "sim:" + SIMULATOR, 76181: "sim:" + SIMULATOR})

    def test_a_build_tool_inside_a_simulator_belongs_to_the_simulator(self):
        processes = run_cost.parse(FIRST, NAMES.replace(f"{RUNTIME}/System/Library/CoreServices/SpringBoard.app/SpringBoard",
                                                        f"{RUNTIME}/usr/bin/xctest"))
        self.assertEqual(run_cost.classify(processes)[76181], "sim:" + SIMULATOR)

    def test_the_hosts_of_a_run_with_no_simulator_are_one_group(self):
        slots = "/Users/dev/Library/Caches/simless/slots/com.rojcarranza.praiselineup"
        app = "Native/PraiseLineup.app/PraiseLineup"
        table = f"""
82267 1 0:03.10 {slots}.simless1/{app} --simless-port 58551 --simless-idle 1800
82301 1 1:12.40 {slots}.simless1-test/{app}
82302 1 0:58.02 {slots}.simless1-test2/{app}
"""
        names = "\n".join(f"{pid} {slots}.{slot}/{app}" for pid, slot in ((82267, "simless1"), (82301, "simless1-test"), (82302, "simless1-test2")))
        self.assertEqual(set(run_cost.classify(run_cost.parse(table, names)).values()), {"simless:simless1"})

    def test_match_sets_apart_builds_that_do_not_name_the_path(self):
        groups = run_cost.classify(run_cost.parse(FIRST, NAMES), "ios/Packages/Domain")
        self.assertEqual((groups[3335], groups[93396], groups[93607]), ("build", "otherbuild", "otherbuild"))

    def test_only_time_used_between_readings_and_footprints_are_added_up(self):
        totals = run_cost.Totals(cores=12)
        memory = run_cost.parse_memory(TOP)
        totals.add(100.0, run_cost.parse(FIRST, NAMES), memory)
        reading = totals.add(102.0, run_cost.parse(SECOND, NAMES), memory)
        # swift-build and xcodebuild used 0.04 s each; the 67 s xcodebuild had used before is not this run's.
        seconds, mib, count = reading["build"]
        self.assertAlmostEqual(seconds, 0.08)
        self.assertEqual((mib, count), (189 + 3.75, 3))
        self.assertEqual(reading["sim:" + SIMULATOR], [0.0, 84.0, 2])
        self.assertAlmostEqual(totals.groups["build"]["cores"], 0.04)

    def test_a_process_started_between_readings_counts_and_a_missed_old_one_does_not(self):
        without = "\n".join(line for line in FIRST.splitlines() if not line.startswith((" 3335", "93396")))
        totals = run_cost.Totals(cores=12)
        totals.add(100.0, run_cost.parse(without, NAMES), {})
        reading = totals.add(102.0, run_cost.parse(SECOND, NAMES), {})
        # 2.23 s fits in two seconds on 12 cores, so swift-build is new; 67.4 s does not, so xcodebuild was only missed.
        self.assertAlmostEqual(reading["build"][0], 2.23)

    def test_processor_times_with_days_and_hours(self):
        self.assertAlmostEqual(run_cost.cpu_seconds("13:46.75"), 826.75)
        self.assertAlmostEqual(run_cost.cpu_seconds("1-02:00:01.50"), 93601.5)


class StopTests(unittest.TestCase):
    """kill reaches run_cost.py alone; a closed terminal and Ctrl-C reach every program of its group."""
    KINDS = ((signal.SIGTERM, False), (signal.SIGHUP, True), (signal.SIGINT, True))

    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.tmp = tmp.name
        for name in ("ps", "top"):
            os.symlink("/usr/bin/true", os.path.join(self.tmp, name))

    def measured(self, python, program, **env):
        """The exit status of a run_cost.py in a process group of its own, what it printed, and whether it left a program going."""
        # Ctrl-C is ignored in what a shell starts in the background, this file included.
        run = subprocess.Popen([sys.executable, *python, "--", *program], stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True,
                               env={**os.environ, "PATH": self.tmp + os.pathsep + os.environ["PATH"], **env}, start_new_session=True,
                               preexec_fn=lambda: signal.signal(signal.SIGINT, signal.SIG_DFL))
        status = run.wait()
        try:
            os.killpg(run.pid, signal.SIGKILL)
            left = True
        except ProcessLookupError:
            left = False
        return status, run.communicate()[0], left

    def test_a_stop_during_the_first_reading_ends_it_and_the_program_never_starts(self):
        os.remove(os.path.join(self.tmp, "top"))
        with open(os.path.join(self.tmp, "top"), "w") as f:
            f.write('#!/bin/sh\nkill -s "$STOP" -- "$WHOM$PPID"\n')
        os.chmod(f.name, 0o755)
        for number, group in self.KINDS:
            with self.subTest(stop=number.name):
                status, printed, left = self.measured([run_cost.__file__], ["echo", "program started"],
                                                      STOP=number.name.removeprefix("SIG"), WHOM="-" if group else "")
                self.assertEqual((status, printed, left), (128 + number, "stopped before the program started\n", False))

    def test_a_stop_at_any_step_of_the_start_leaves_no_program_going(self):
        def stopped(step, number, group):
            """The steps it took, and what did not go by the rule. A program no stop reaches ends by itself, with status 0."""
            steps = os.path.join(self.tmp, f"steps-{step}-{number}")
            status, printed, left = self.measured(
                ["-c", STOPPED_AT, os.path.dirname(run_cost.__file__), str(step), str(int(number)), str(int(group))], ["sleep", "10"],
                RUN_COST_STEPS=steps)
            with open(steps) as f:
                return int(f.read()), None if status in (-number, 128 + number) and not left else (step, status, left, printed[-300:])

        with concurrent.futures.ThreadPoolExecutor(4) as pool:
            for number, group in self.KINDS:
                with self.subTest(stop=number.name):
                    steps, wrong = stopped(sys.maxsize, number, group)
                    self.assertIsNone(wrong)
                    # The steps that start the program are among them, not only those before it.
                    self.assertGreater(steps, 60)
                    results = pool.map(lambda step: stopped(step, number, group), range(steps))
                    self.assertEqual([wrong for _, wrong in results if wrong], [])


if __name__ == "__main__":
    unittest.main()
