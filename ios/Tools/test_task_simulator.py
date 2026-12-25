#!/usr/bin/env python3
"""Tests for task_simulator.sh: how it reads the simulator list (issue #137), what counts as a run using a simulator and
the run command (issue #635), the runtime a new simulator runs (issue #944), the line that lets two task simulators
run at once (issue #1287), and the simulator a run leaves booted for the next one.

Intent (issue #137): `task_simulator.sh up`, `down` and `delete` stop with an error when the simulator list cannot
be read, instead of acting as if the task's simulator did not exist. Under heavy load `down` printed
"no simulator named PL-<id> iPhone 18 Pro" and exited 0 while the simulator's record in the device set still read
booted, so it stayed booted; `up` would have made a second simulator with the same name.

Each test runs the script with stand-ins for xcrun, ps and xcodebuild on PATH and a scratch HOME whose device set holds
the records, so no real simulator is read, booted, shut down or deleted; one test also reads the Mac's own process list
for the holder a run really starts. The lists below are copied from readings of
`xcrun simctl list devices` on Xcode 27.2, cut to a few lines; the records have the keys and form of a real
device.plist. Run with: python3 ios/Tools/test_task_simulator.py
"""

import itertools
import json
import os
import plistlib
import shutil
import signal
import subprocess
import tempfile
import threading
import unittest
import uuid
from datetime import datetime, timezone

TOOLS = os.path.dirname(os.path.abspath(__file__))

TASK = "5ca1ab1e"
NAME = f"PL-{TASK} iPhone 18 Pro"
UDID = "8103A495-CFBE-40FF-89D0-418FE5CE2685"
NEW_UDID = "DB7A6BAA-A1E6-4D67-8D06-FF3866FE0148"
BASE_UDID = "7C0D5E11-2B3A-4C4D-9E5F-6A7B8C9D0E1F"

# A full reading with the task's simulator booted (simctl ends each device line with a space).
LIST_BOOTED = f"""== Devices ==
-- iOS 27.0 --
    iPhone 18 Pro (A925741C-8F0D-47ED-8031-5527B831ECCD) (Shutdown)
    {NAME} ({UDID}) (Booted)
    PL-9fd58f4a iPhone 18 Pro (6A537B22-3A99-489B-985F-7CA842899011) (Shutdown)
-- iOS 27.2 --
    PL-gate iPhone 18 Pro (834A1AC5-C8C5-4557-BAE7-C074F6A24F18) (Shutdown)
"""
# The same Mac's reading without the task's simulator.
LIST_WITHOUT = """== Devices ==
-- iOS 27.0 --
    iPhone 18 Pro (A925741C-8F0D-47ED-8031-5527B831ECCD) (Shutdown)
    PL-9fd58f4a iPhone 18 Pro (6A537B22-3A99-489B-985F-7CA842899011) (Shutdown)
-- iOS 27.2 --
    PL-gate iPhone 18 Pro (834A1AC5-C8C5-4557-BAE7-C074F6A24F18) (Shutdown)
"""
# What simctl prints, with exit 0, for a device set it reads no simulators from.
LIST_NO_DEVICES = """== Devices ==
-- iOS 27.0 --
-- iOS 27.1 --
-- iOS 27.2 --
-- iOS 27.2 --
"""

XCRUN = """#!/bin/sh
# Stands in for xcrun simctl: prints $PL_LIST for `simctl list devices` (or fails as simctl does when
# $PL_LIST_STATUS is set) and $PL_RUNTIMES for `simctl list -j runtimes available`, and notes every other simctl
# command in $PL_MARKS. create, clone, boot and shutdown change the list as simctl's would: a new simulator is listed shut down,
# and boot and shutdown change its state, one change at a time, as runs at the same time share the list.
change() {
  lockf -k "$PL_LIST.lock" sh -c 'sed "$1" "$2" > "$2.new" && mv "$2.new" "$2"' sh "$1" "$PL_LIST"
}
case "$1 $2 $3" in
  "simctl list devices")
    if [ -n "$PL_LIST_STATUS" ]; then
      echo "Provided set path does not exist: $HOME/Library/Developer/CoreSimulator/Devices" >&2
      exit "$PL_LIST_STATUS"
    fi
    cat "$PL_LIST"
    exit 0 ;;
  "simctl list -j")
    cat "$PL_RUNTIMES"
    exit 0 ;;
  "simctl list devicetypes")
    echo "iPhone 18 Pro (com.apple.CoreSimulator.SimDeviceType.iPhone-18-Pro)"
    echo "iPhone 18 Pro Max (com.apple.CoreSimulator.SimDeviceType.iPhone-18-Pro-Max)"
    echo "iPhone Duo (com.apple.CoreSimulator.SimDeviceType.iPhone-Duo)"
    exit 0 ;;
esac
echo "$*" >> "$PL_MARKS"
case "$1 $2" in
  "simctl create")
    case "$3" in "PL-base "*) made=$PL_BASE_UDID ;; *) made=$PL_NEW_UDID ;; esac
    echo "    $3 ($made) (Shutdown) " >> "$PL_LIST"
    echo "$made" ;;
  "simctl clone")
    echo "    $4 ($PL_NEW_UDID) (Shutdown) " >> "$PL_LIST"
    echo "$PL_NEW_UDID" ;;
  "simctl boot") change "s/($3) (Shutdown)/($3) (Booted)/" ;;
  "simctl shutdown") change "s/($3) (Booted)/($3) (Shutdown)/" ;;
  "simctl spawn") case "$*" in *"launchctl print"*) exit 1 ;; esac ;;
esac
exit 0
"""

XCODEBUILD = """#!/bin/sh
# Stands in for xcodebuild: notes its arguments in $PL_MARKS and exits with $PL_XCODEBUILD_STATUS (default 0). With
# $PL_XCODEBUILD_SIGNAL set it first sends that signal to its process group, as the load line does to stop a run.
echo "xcodebuild $*" >> "$PL_MARKS"
if [ -n "$PL_XCODEBUILD_SIGNAL" ]; then
  kill -s "$PL_XCODEBUILD_SIGNAL" 0
  sleep 5
fi
exit "${PL_XCODEBUILD_STATUS:-0}"
"""

PS = """#!/bin/sh
# Stands in for ps: reads the processes in $PL_PS, one "<pid><tab><program><tab><command line>" line each, and prints
# what task_simulator.sh asks for: every process's id and program (argv[0], as macOS ps prints comm), or one's command line.
case "$*" in
  "-axww -o pid=,comm=") awk -F '\\t' '{ printf "%5d %s\\n", $1, $2 }' "$PL_PS" ;;
  "-axww -o args=")
    awk -F '\\t' '{ print $3 }' "$PL_PS"
    # With $PL_PS_REAL set, the Mac's own processes too: the holder a run really starts, which no reading stands in for.
    [ -z "$PL_PS_REAL" ] || /bin/ps -axww -o args= ;;
  "-axww -o pid=,ppid=,time=,args=") ;;
  "-ww -o args= -p "*) awk -F '\\t' -v p="$5" '$1 == p { print $3; found = 1 } END { exit !found }' "$PL_PS" ;;
  *) echo "ps stand-in: unexpected arguments: $*" >&2; exit 2 ;;
esac
"""


# Readings of `xcrun simctl list -j runtimes available` on Xcode 27.2, each runtime's supported device types cut to the ones
# these tests make and its paths left out. Only the iPhone Duo's own runtimes, iOS 27.1 and its iOS 27.2, make an iPhone Duo.
IPHONE_18_PRO = {"name": "iPhone 18 Pro", "productFamily": "iPhone",
                 "identifier": "com.apple.CoreSimulator.SimDeviceType.iPhone-18-Pro"}
IPHONE_DUO = {"name": "iPhone Duo", "productFamily": "iPhone", "identifier": "com.apple.CoreSimulator.SimDeviceType.iPhone-Duo"}


def runtime(identifier, version, build, device_type):
    return {"isAvailable": True, "version": version, "isInternal": False, "buildversion": build,
            "supportedArchitectures": ["arm64"], "supportedDeviceTypes": [device_type],
            "identifier": "com.apple.CoreSimulator.SimRuntime." + identifier, "platform": "iOS", "name": "iOS " + version}


IOS_27_0 = runtime("iOS-27-0", "27.0", "24A434", IPHONE_18_PRO)
IOS_27_1_DUO = runtime("iOS-27-1", "27.1", "24A94425", IPHONE_DUO)
IOS_27_2 = runtime("iOS-27-2", "27.2", "24B8117", IPHONE_18_PRO)
IOS_27_2_DUO = runtime("iOS-27-2-iPhone19-4", "27.2", "24B91016s", IPHONE_DUO)
# A Mac with every iOS 27 runtime installed, as simctl orders them.
RUNTIMES_ALL = [IOS_27_0, IOS_27_1_DUO, IOS_27_2, IOS_27_2_DUO]
# A Mac with only the iOS 27.2 runtimes: its simulator list shows the iPhone Duo's iOS 27.2 before the other one.
RUNTIMES_27_2 = [IOS_27_2_DUO, IOS_27_2]


class ScratchSimulators(unittest.TestCase):
    """Stand-ins for xcrun, ps and xcodebuild on PATH and a scratch HOME whose device set holds the records."""

    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        bins = os.path.join(self.tmp.name, "bin")
        os.mkdir(bins)
        for name, text in (("xcrun", XCRUN), ("ps", PS), ("xcodebuild", XCODEBUILD)):
            with open(os.path.join(bins, name), "w") as f:
                f.write(text)
            os.chmod(os.path.join(bins, name), 0o755)
        self.home = os.path.join(self.tmp.name, "home")
        self.devices = os.path.join(self.home, "Library", "Developer", "CoreSimulator", "Devices")
        os.makedirs(self.devices)
        self.marks = os.path.join(self.tmp.name, "marks.txt")
        open(self.marks, "w").close()
        self.list_file = os.path.join(self.tmp.name, "list.txt")
        self.ps_file = os.path.join(self.tmp.name, "ps.txt")
        self.runtimes_file = os.path.join(self.tmp.name, "runtimes.json")
        self.runs([])
        self.has_runtimes(RUNTIMES_ALL)
        self.env = dict(
            os.environ,
            PATH=bins + os.pathsep + os.environ["PATH"],
            HOME=self.home,
            PL_MARKS=self.marks,
            PL_LIST=self.list_file,
            PL_PS=self.ps_file,
            PL_RUNTIMES=self.runtimes_file,
            PL_NEW_UDID=NEW_UDID,
            PL_BASE_UDID=BASE_UDID,
            PL_SIM_POLL="0.1",
        )
        for name in ("PL_LIST_STATUS", "PL_XCODEBUILD_STATUS", "PL_XCODEBUILD_SIGNAL",
                     "PL_PS_REAL", "PL_SIM_RUNTIME"):
            self.env.pop(name, None)

    def reads(self, text):
        # Moved into place whole, as a run waiting in the line reads the list meanwhile.
        with open(self.list_file + ".next", "w") as f:
            f.write(text)
        os.replace(self.list_file + ".next", self.list_file)

    def has_runtimes(self, runtimes):
        with open(self.runtimes_file, "w") as f:
            json.dump({"runtimes": runtimes}, f, indent=2)

    def runs(self, processes):
        """The processes ps reads: (pid, program, command line) each, {home} standing for the scratch HOME."""
        with open(self.ps_file, "w") as f:
            for pid, program, command in processes:
                f.write("%d\t%s\t%s\n" % (pid, program.format(home=self.home), command.format(home=self.home)))

    def list_fails(self):
        self.env["PL_LIST_STATUS"] = "1"

    def record(self, udid, name, state, deleted=False):
        """Writes a device.plist as CoreSimulator does: state 3 is booted, 1 shut down."""
        folder = os.path.join(self.devices, udid)
        os.mkdir(folder)
        with open(os.path.join(folder, "device.plist"), "wb") as f:
            plistlib.dump(
                {
                    "UDID": udid,
                    "deviceType": "com.apple.CoreSimulator.SimDeviceType.iPhone-18-Pro",
                    "isDeleted": deleted,
                    "isEphemeral": False,
                    "lastUsedAt": datetime(2026, 11, 8, 9, 38, 27, tzinfo=timezone.utc),
                    "name": name,
                    "runtime": "com.apple.CoreSimulator.SimRuntime.iOS-27-0",
                    "runtimePolicy": "System",
                    "state": state,
                },
                f,
            )

    def waiting_record(self, udid):
        """The file that says a run left this simulator booted; its time is when that run ended."""
        return os.path.join(self.home, "Library", "Caches", "praiselineup", "booted-simulators", udid + ".idle")

    def changes(self):
        with open(self.marks) as f:
            return f.read()

    def copy_scripts(self, tools):
        """Copies the script and the ones it runs to tools; returns the script's path there."""
        os.makedirs(tools)
        for script in ("task_simulator.sh", "build_in_checkout.sh", "close_pasteboard_link.sh", "keep_keys_on_screen.sh", "remove_app.sh",
                       "settle_simulator.py"):
            shutil.copy(os.path.join(TOOLS, script), tools)
        return os.path.join(tools, "task_simulator.sh")


class TaskWorkingCopy(ScratchSimulators):
    """The script as a crewmate's task runs it, from a copy in a scratch working copy."""

    def setUp(self):
        super().setUp()
        self.script = self.copy_scripts(os.path.join(self.tmp.name, "clone", "ios", "Tools"))

    def run_command(self, *words, **options):
        return subprocess.run(["sh", self.script, *words], env=self.env, capture_output=True, text=True, timeout=60,
                              **options)

    def run_script(self, command, *options):
        return self.run_command(command, "--task", TASK, *options)


class TaskSimulatorList(TaskWorkingCopy):
    """How up, down and delete read the simulator list."""

    # A list that cannot be read stops the command, which changes nothing.

    def assert_refused(self, result):
        self.assertEqual(result.returncode, 1, result.stderr)
        self.assertIn("could not read the simulator list", result.stderr)
        self.assertNotIn("no simulator named", result.stderr)
        self.assertEqual(self.changes(), "")

    def test_failed_list_stops_up_down_and_delete(self):
        self.record(UDID, NAME, 3)
        self.list_fails()
        for command in ("up", "down", "delete"):
            with self.subTest(command=command):
                self.assert_refused(self.run_script(command))

    def test_empty_list_stops_up_down_and_delete(self):
        self.record(UDID, NAME, 3)
        self.reads("")
        for command in ("up", "down", "delete"):
            with self.subTest(command=command):
                self.assert_refused(self.run_script(command))

    def test_list_that_leaves_out_a_recorded_simulator_stops_up_down_and_delete(self):
        self.record(UDID, NAME, 3)
        for listed in (LIST_NO_DEVICES, LIST_WITHOUT):
            self.reads(listed)
            for command in ("up", "down", "delete"):
                with self.subTest(command=command, listed=listed.count("\n")):
                    result = self.run_script(command)
                    self.assert_refused(result)
                    self.assertIn(f"{UDID}, booted", result.stderr)

    # A list read in full still works as before.

    def test_down_shuts_down_the_listed_booted_simulator(self):
        self.record(UDID, NAME, 3)
        self.reads(LIST_BOOTED)
        result = self.run_script("down")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(self.changes(), f"simctl shutdown {UDID}\n")

    def test_down_and_delete_with_no_simulator_anywhere_change_nothing(self):
        self.record(UDID, NAME, 1, deleted=True)
        self.reads(LIST_WITHOUT)
        for command in ("down", "delete"):
            with self.subTest(command=command):
                result = self.run_script(command)
                self.assertEqual(result.returncode, 0, result.stderr)
                self.assertIn(f"no simulator named {NAME}", result.stderr)
                self.assertEqual(self.changes(), "")

    def test_up_with_no_simulator_anywhere_creates_and_boots_one(self):
        self.reads(LIST_WITHOUT)
        result = self.run_script("up")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(result.stdout, f"{NEW_UDID}\n")
        made = self.changes().splitlines()
        self.assertEqual(
            made[:7],
            [
                "simctl create PL-base iOS-27-0 iPhone 18 Pro com.apple.CoreSimulator.SimDeviceType.iPhone-18-Pro "
                "com.apple.CoreSimulator.SimRuntime.iOS-27-0",
                f"simctl boot {BASE_UDID}",
                f"simctl bootstatus {BASE_UDID} -b",
                f"simctl shutdown {BASE_UDID}",
                f"simctl clone {BASE_UDID} {NAME}",
                f"simctl boot {NEW_UDID}",
                f"simctl bootstatus {NEW_UDID} -b",
            ],
        )


# A run waiting in a line (issue #635): crewmates queue their builds and tests in a line that holds them while the Mac
# is short of processors or memory, infinitary-load-axi run ... -- xcodebuild ... -destination id=<id>. The wrapper's
# command line names xcodebuild and the simulator while the run only waits, and down and sweep read that as a run
# using it, so the simulator stayed booted for hours before its run started. Booted simulators then filled the Mac's
# memory, which kept more runs waiting. Only a program that runs on the simulator counts now, or a run's holder from its
# boot until it ends, and run boots it only once it starts, so a run placed after the line's -- boots none while it
# waits.
# The readings are cut from `ps -axww -o pid=,comm=` and `ps -ww -o args=` on a Mac with Xcode 27.2 while such runs
# waited and ran, with {home} for the home folder and the task's simulator's id for the one they named.

HOLD = "378f833a-526a-4ba0-a30c-f4c0a1621cca"
WRAPPER = "/Applications/Infinitary.app/Contents/Resources/axi-bin/infinitary-load-run"
SIMULATOR = (66578, "launchd_sim", f"launchd_sim {{home}}/Library/Developer/CoreSimulator/Devices/{UDID}/data/var/run/launchd_bootstrap.plist")
TEST_RUN = (f"xcodebuild -project ios/PraiseLineup.xcodeproj -scheme PraiseLineup -destination platform=iOS Simulator,id={UDID} "
            "-only-testing:PraiseLineupTests/DateIdentityTests test")
# A run waiting in the line: the task's shell, the wrapper and its job group, which asks every few seconds to start.
WAITING = [
    (67650, "/bin/zsh", f"/bin/zsh -c infinitary-load-axi run --processors 6 --memory-mib 12000 -- {TEST_RUN}"),
    (67671, "/bin/bash", f"/bin/bash {WRAPPER} run --processors 6 --memory-mib 12000 -- {TEST_RUN}"),
    (67672, "/bin/bash", f"/bin/bash {WRAPPER} _group run --processors 6 --memory-mib 12000 -- {TEST_RUN}"),
    SIMULATOR,
]
# The same run once let in: the wrapper's supervisor started xcodebuild.
RUNNING = WAITING[1:2] + [
    (13240, "/Applications/Infinitary.app/Contents/Resources/axi-bin/../load-bin/infinitary-load-supervisor",
     f"/Applications/Infinitary.app/Contents/Resources/axi-bin/../load-bin/infinitary-load-supervisor {WRAPPER} {HOLD} {TEST_RUN}"),
    (60223, "/Applications/Xcode.app/Contents/Developer/usr/bin/xcodebuild",
     "/Applications/Xcode.app/Contents/Developer/usr/bin/" + TEST_RUN),
    SIMULATOR,
]
# A UI test runner on the simulator, which runs from the simulator's own folder.
RUNNER_PATH = (f"{{home}}/Library/Developer/CoreSimulator/Devices/{UDID}/data/Containers/Bundle/Application/"
               "54E93408-B664-4766-B41F-3BD8580CD38D/PraiseLineupUITests-Runner.app/PraiseLineupUITests-Runner")
UI_RUNNER = [(56206, RUNNER_PATH, RUNNER_PATH), SIMULATOR]
LIST_SHUT_DOWN = LIST_BOOTED.replace(f"({UDID}) (Booted)", f"({UDID}) (Shutdown)")


class RunsOnTheSimulator(TaskWorkingCopy):
    """What counts as a run using the task's simulator, and run, which boots it for its program and leaves it booted."""

    def run_sweep(self):
        return self.run_command("sweep")

    def run_program(self, *program, **options):
        return self.run_command("run", "--task", TASK, "--", *program, **options)

    def test_down_and_sweep_shut_down_a_simulator_whose_run_only_waits_in_the_line(self):
        self.runs(WAITING)
        for shut in (lambda: self.run_script("down"), self.run_sweep):
            with self.subTest(command=shut):
                self.reads(LIST_BOOTED)
                open(self.marks, "w").close()
                result = shut()
                self.assertEqual(result.returncode, 0, result.stderr)
                self.assertEqual(self.changes(), f"simctl shutdown {UDID}\n")

    def test_down_sweep_and_delete_leave_a_simulator_a_build_or_test_runs_on(self):
        for reading in (RUNNING, UI_RUNNER):
            self.runs(reading)
            self.reads(LIST_BOOTED)
            with self.subTest(program=reading[-2][1]):
                for command, code in (("down", 1), ("sweep", 0), ("delete", 1)):
                    result = self.run_sweep() if command == "sweep" else self.run_script(command)
                    self.assertEqual(result.returncode, code, result.stderr)
                    self.assertIn(f"left running: a build or test run is using {UDID}", result.stderr)
                    self.assertEqual(self.changes(), "")

    def test_a_run_holds_its_simulator_from_its_boot_until_its_program_ends(self):
        # Between a run's programs no build or test names the simulator, so down, sweep and delete in another shell read
        # the holder the run really starts, in the Mac's own process list. A fresh id keeps the holder of another copy of
        # these tests, running at the same time, out of this reading.
        udid = str(uuid.uuid4()).upper()
        self.env["PL_PS_REAL"] = "1"
        self.reads(LIST_SHUT_DOWN.replace(UDID, udid))
        out = os.path.join(self.tmp.name, "out")
        os.mkdir(out)
        steps = ('sh "$1" down --task "$3" > "$2/down.txt" 2>&1; echo "exit $?" >> "$2/down.txt"; '
                 'sh "$1" sweep > "$2/sweep.txt" 2>&1; echo "exit $?" >> "$2/sweep.txt"; '
                 'sh "$1" delete --task "$3" > "$2/delete.txt" 2>&1; echo "exit $?" >> "$2/delete.txt"')
        result = self.run_program("sh", "-c", steps, "sh", self.script, out, TASK)
        self.assertEqual(result.returncode, 0, result.stderr)
        for command, code in (("down", 1), ("sweep", 0), ("delete", 1)):
            with self.subTest(command=command):
                with open(os.path.join(out, command + ".txt")) as f:
                    text = f.read()
                self.assertIn(f"left running: a build or test run is using {udid}", text)
                self.assertTrue(text.endswith(f"exit {code}\n"), text)
        self.assertEqual(self.changes().splitlines(),
                         [f"simctl boot {udid}", f"simctl bootstatus {udid} -b", f"simctl bootstatus {udid} -b",
                          f"simctl uninstall {udid} com.rojcarranza.praiselineup"])

    def test_run_boots_the_simulator_runs_the_program_on_it_and_leaves_it_booted(self):
        # xcodebuild's exit status when a test fails, which the run must keep.
        self.env["PL_XCODEBUILD_STATUS"] = "65"
        self.reads(LIST_SHUT_DOWN)
        result = self.run_program("xcodebuild", "-project", "ios/PraiseLineup.xcodeproj", "-scheme", "PraiseLineup",
                                  "-destination", "platform=iOS Simulator,id={udid}", "test")
        self.assertEqual(result.returncode, 65, result.stderr)
        self.assertEqual(
            self.changes().splitlines(),
            [
                f"simctl boot {UDID}",
                f"simctl bootstatus {UDID} -b",
                # Issue #1297: the app an earlier run left, with its Live Activities, is removed before the program starts.
                f"simctl bootstatus {UDID} -b",
                f"simctl uninstall {UDID} com.rojcarranza.praiselineup",
                "xcodebuild -project ios/PraiseLineup.xcodeproj -scheme PraiseLineup "
                f"-destination platform=iOS Simulator,id={UDID} test",
            ],
        )

    def test_a_run_stopped_by_a_signal_leaves_its_simulator_waiting(self):
        # A task stopped mid-run: the load line passes the stop to the run's whole process group.
        self.env["PL_XCODEBUILD_SIGNAL"] = "TERM"
        self.reads(LIST_SHUT_DOWN)
        result = self.run_program("xcodebuild", "-destination", "platform=iOS Simulator,id={udid}", "test",
                                  start_new_session=True)
        self.assertEqual(result.returncode, 143, result.stderr)
        self.assertNotIn("simctl shutdown", self.changes())
        self.assertTrue(os.path.exists(self.waiting_record(UDID)))


# Closed tasks' simulators (PLS-836, the captain's ask: leftover simulators of finished tasks must clean up without a task
# spending effort on it). run and up delete a PL-<id> simulator whose task has no working copy in Infinitary's worktrees
# folders on this Mac, before they boot. The list is cut from a reading on a Mac that held leftovers.

CLOSED_ID, CLOSED_UDID = "3e38ebf4", "1B1E4D3A-0C5B-4F43-9E0A-7C8A4D3E2A10"
OPEN_ID, OPEN_UDID = "bfecd984", "2C2F5E4B-1D6C-4A54-8F1B-8D9B5E4F3B21"
BUSY_ID, BUSY_UDID = "a1b2c3d4", "3D306F5C-2E7D-4B65-9A2C-9EAC6F5A4C32"
LIST_LEFTOVERS = f"""== Devices ==
-- iOS 27.0 --
    iPhone 18 Pro (A925741C-8F0D-47ED-8031-5527B831ECCD) (Shutdown)
    {NAME} ({UDID}) (Shutdown)
    PL-{CLOSED_ID} iPhone 18 Pro ({CLOSED_UDID}) (Booted)
    PL-{OPEN_ID} iPad Pro 11-inch (M5) ({OPEN_UDID}) (Shutdown)
    PL-{BUSY_ID} iPhone 18 Pro ({BUSY_UDID}) (Shutdown)
    PL-gate iPhone 18 Pro (834A1AC5-C8C5-4557-BAE7-C074F6A24F18) (Shutdown)
    PL-nightly iPhone 18 Pro (4E417A6D-3F8E-4C76-8B3D-AFBD7A6B5D43) (Shutdown)
    PL-run 44279 iPhone 18 Pro (5F528B7E-4A9F-4D87-9C4E-B0CE8B7C6E54) (Shutdown)
"""
KEPT = (UDID, OPEN_UDID, BUSY_UDID, "A925741C", "834A1AC5", "4E417A6D", "5F528B7E")


class ClosedTaskSimulators(TaskWorkingCopy):
    def setUp(self):
        super().setUp()
        self.worktrees = os.path.join(self.home, "Library", "Application Support", "infinitary", "worktrees")
        self.reads(LIST_LEFTOVERS)

    def open_task(self, task_id, parent="worktrees"):
        os.makedirs(os.path.join(self.home, "Library", "Application Support", "infinitary", parent, task_id), exist_ok=True)

    def test_up_deletes_the_simulator_of_a_closed_task_and_keeps_every_other(self):
        self.open_task(OPEN_ID, "work/worktrees")
        self.runs([(70001, "xcodebuild", f"xcodebuild -destination id={BUSY_UDID} test")])
        result = self.run_script("up")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertIn(f"deleted the simulator of closed task {CLOSED_ID}", result.stderr)
        changes = self.changes()
        self.assertIn(f"simctl shutdown {CLOSED_UDID}\nsimctl delete {CLOSED_UDID}\n", changes)
        for kept in KEPT:
            self.assertNotIn(f"delete {kept}", changes)
            self.assertNotIn(f"shutdown {kept}", changes)

    def test_up_deletes_a_tasks_simulator_only_when_the_task_is_closed_and_nothing_uses_it(self):
        # Issue #1310: a working copy in window-profile/worktrees did not count, so open tasks lost their simulators.
        # Every case of: the worktrees folder that holds the task's working copy (or none), which other worktrees folders
        # exist, and whether a test runs on the simulator. With no folder at all, nothing says the task is closed.
        folders = ("worktrees", "work/worktrees", "window-profile/worktrees")
        app_data = os.path.join(self.home, "Library", "Application Support", "infinitary")
        for holds in (None, *folders):
            for present in itertools.product((False, True), repeat=len(folders)):
                existing = {folder for folder, there in zip(folders, present) if there}
                if holds is not None and holds not in existing:
                    continue
                for busy in (False, True):
                    with self.subTest(holds=holds, existing=sorted(existing), busy=busy):
                        shutil.rmtree(app_data, ignore_errors=True)
                        for folder in existing:
                            os.makedirs(os.path.join(app_data, folder))
                        if holds is not None:
                            self.open_task(OPEN_ID, holds)
                        self.reads(LIST_LEFTOVERS)
                        self.runs([(70001, "xcodebuild", f"xcodebuild -destination id={OPEN_UDID} test")] if busy else [])
                        open(self.marks, "w").close()
                        result = self.run_script("up")
                        self.assertEqual(result.returncode, 0, result.stderr)
                        deleted = f"simctl delete {OPEN_UDID}" in self.changes().splitlines()
                        self.assertEqual(deleted, bool(existing) and holds is None and not busy)

    def test_run_deletes_the_simulator_of_a_closed_task_before_the_program_starts(self):
        self.open_task(OPEN_ID)
        result = self.run_script("run", "--", "xcodebuild", "x")
        self.assertEqual(result.returncode, 0, result.stderr)
        marks = self.changes().splitlines()
        self.assertLess(marks.index(f"simctl delete {CLOSED_UDID}"), marks.index("xcodebuild x"))

    def test_a_missing_worktrees_folder_changes_nothing(self):
        result = self.run_script("up")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertNotIn("simctl delete", self.changes())

    def test_a_list_that_cannot_be_read_deletes_nothing(self):
        self.open_task(OPEN_ID)
        self.list_fails()
        self.assertEqual(self.run_script("up").returncode, 1)
        self.assertEqual(self.changes(), "")

    def test_down_and_delete_do_not_delete_other_tasks_simulators(self):
        self.open_task(OPEN_ID)
        for command in ("down", "delete"):
            self.run_script(command)
        self.assertNotIn(f"delete {CLOSED_UDID}", self.changes())

    def test_a_bare_command_finds_the_task_in_the_working_copys_folder_name(self):
        # The crewmate branches are inf/<words>-<code>, which the script did not read, so a bare command exited 2.
        tools = os.path.join(self.worktrees, TASK, "ios", "Tools")
        script = self.copy_scripts(tools)
        self.open_task(OPEN_ID)
        self.reads(LIST_BOOTED)
        result = subprocess.run(["sh", script, "down"], env=self.env, capture_output=True, text=True, timeout=60)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(self.changes(), f"simctl shutdown {UDID}\n")


# The runtime a new simulator runs (issue #944): the script made every simulator on iOS 27.0, so on a Mac with only the
# iOS 27.2 runtimes simctl answered "Invalid runtime" and no task could test there without setting PL_SIM_RUNTIME, and on
# every Mac an iPhone Duo, which iOS 27.0 cannot make, failed with "Incompatible device". A new simulator now runs the
# lowest runtime the Mac has, iOS 27.0 or later, that can make its device.


class NewSimulatorRuntime(TaskWorkingCopy):
    def setUp(self):
        super().setUp()
        self.reads(LIST_WITHOUT)

    def created(self):
        return [line for line in self.changes().splitlines() if line.startswith("simctl create ")]

    def test_up_on_a_mac_without_ios_27_0_makes_the_simulator_on_ios_27_2(self):
        self.has_runtimes(RUNTIMES_27_2)
        result = self.run_script("up")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(self.created(), ["simctl create PL-base iOS-27-2 iPhone 18 Pro "
                                          "com.apple.CoreSimulator.SimDeviceType.iPhone-18-Pro "
                                          "com.apple.CoreSimulator.SimRuntime.iOS-27-2"])

    def test_up_makes_an_iphone_duo_on_the_lowest_runtime_that_can(self):
        for runtimes, made_on in ((RUNTIMES_ALL, "iOS-27-1"), (RUNTIMES_27_2, "iOS-27-2-iPhone19-4")):
            with self.subTest(made_on=made_on):
                self.reads(LIST_WITHOUT)
                self.has_runtimes(runtimes)
                open(self.marks, "w").close()
                result = self.run_script("up", "--device", "iPhone Duo")
                self.assertEqual(result.returncode, 0, result.stderr)
                self.assertEqual(self.created(), [f"simctl create PL-base {made_on} iPhone Duo "
                                                  "com.apple.CoreSimulator.SimDeviceType.iPhone-Duo "
                                                  f"com.apple.CoreSimulator.SimRuntime.{made_on}"])

    def test_a_mac_with_no_runtime_for_the_device_makes_nothing(self):
        # No runtime listed, as on a Mac whose Xcode has no iOS runtime installed.
        self.has_runtimes([])
        for command in ("up", "run"):
            with self.subTest(command=command):
                program = ("--", "xcodebuild", "test") if command == "run" else ()
                result = self.run_script(command, *program)
                self.assertEqual(result.returncode, 1, result.stderr)
                self.assertIn("no runtime on this Mac of iOS 27.0 or later can make the device type 'iPhone 18 Pro'",
                              result.stderr)
                self.assertEqual(self.changes(), "")

    def test_pl_sim_runtime_names_the_runtime(self):
        self.env["PL_SIM_RUNTIME"] = "com.apple.CoreSimulator.SimRuntime.iOS-27-2"
        result = self.run_script("up")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(self.created(), ["simctl create PL-base iOS-27-2 iPhone 18 Pro "
                                          "com.apple.CoreSimulator.SimDeviceType.iPhone-18-Pro "
                                          "com.apple.CoreSimulator.SimRuntime.iOS-27-2"])


# New simulators are copies (the approved plan: make new task simulators as copies of a booted, settled one if that costs
# what a later boot costs; measured 214 processor-seconds against 216, and 535 for a newly created one).


class CopiedSimulator(TaskWorkingCopy):
    BASE_LINE = f"    PL-base iOS-27-0 iPhone 18 Pro ({BASE_UDID}) (Shutdown) \n"

    def test_a_second_new_simulator_copies_the_base_without_booting_it(self):
        self.reads(LIST_WITHOUT)
        self.assertEqual(self.run_script("up").returncode, 0)
        open(self.marks, "w").close()
        result = self.run_command("up", "--task", "bfecd984")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(self.changes().splitlines()[:2],
                         [f"simctl clone {BASE_UDID} PL-bfecd984 iPhone 18 Pro", f"simctl boot {NEW_UDID}"])

    def test_a_new_base_is_shut_down_only_after_the_wait_for_its_processes(self):
        self.reads(LIST_WITHOUT)
        result = self.run_script("up")
        self.assertEqual(result.returncode, 0, result.stderr)
        # The stand-in ps shows no processes, which settle_simulator.py says of the simulator it waited for.
        self.assertIn(f"simulator {BASE_UDID}: found none of its processes", result.stderr)

    def test_a_base_the_list_left_out_is_not_made_twice(self):
        self.record(BASE_UDID, "PL-base iOS-27-0 iPhone 18 Pro", 1)
        self.reads(LIST_WITHOUT)
        result = self.run_script("up")
        self.assertEqual(result.returncode, 1, result.stderr)
        self.assertIn(f"left out PL-base iOS-27-0 iPhone 18 Pro, which the device set holds ({BASE_UDID}, shut down)", result.stderr)
        self.assertEqual(self.changes(), "")

    def test_a_base_whose_making_was_stopped_is_made_again(self):
        self.reads(LIST_WITHOUT + self.BASE_LINE)
        result = self.run_script("up")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(self.changes().splitlines()[:2],
                         [f"simctl shutdown {BASE_UDID}", f"simctl delete {BASE_UDID}"])
        self.assertIn(f"simctl clone {BASE_UDID} {NAME}", self.changes())

    def test_sweep_shuts_down_a_base_left_booted(self):
        self.reads(LIST_WITHOUT + self.BASE_LINE.replace("(Shutdown)", "(Booted)"))
        result = self.run_command("sweep")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(self.changes(), f"simctl shutdown {BASE_UDID}\n")


# Two task simulators at once (issue #1287): every booted simulator holds gigabytes of the Mac's memory, and nothing kept
# many tasks from booting one each. At most two PL-<task id> simulators run at once now; a third run waits in a line, first
# come, first served, and starts when one ends.

LAST_ID, LAST_UDID = "9fd58f4a", "6A537B22-3A99-489B-985F-7CA842899011"
LINE_LIST = f"""== Devices ==
-- iOS 27.0 --
    iPhone 18 Pro (A925741C-8F0D-47ED-8031-5527B831ECCD) (Shutdown)
    {NAME} ({UDID}) (Shutdown)
    PL-{CLOSED_ID} iPhone 18 Pro ({CLOSED_UDID}) (Shutdown)
    PL-{OPEN_ID} iPad Pro 11-inch (M5) ({OPEN_UDID}) (Shutdown)
    PL-{BUSY_ID} iPhone 18 Pro ({BUSY_UDID}) (Shutdown)
    PL-{LAST_ID} iPhone 18 Pro ({LAST_UDID}) (Shutdown)
    PL-gate iPhone 18 Pro (834A1AC5-C8C5-4557-BAE7-C074F6A24F18) (Shutdown)
    PL-gate run 91293 iPhone 18 Pro (1DC11047-7A63-4FEF-B759-268D230A24BC) (Shutdown)
"""


def booted(*udids):
    """LINE_LIST with these simulators booted."""
    text = LINE_LIST
    for udid in udids:
        text = text.replace(f"({udid}) (Shutdown)", f"({udid}) (Booted)")
    return text


class TwoAtOnce(TaskWorkingCopy):
    # A run's program here says it started, then runs until the test closes its input.
    PROGRAM = ("--", "sh", "-c", "echo started; cat")

    def start(self, command, task, *options):
        process = subprocess.Popen(["sh", self.script, command, "--task", task, *options], env=self.env, text=True,
                                   stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=subprocess.PIPE,
                                   start_new_session=True)
        # A command that never says what a test waits for is killed, so the test reads "" and fails instead of hanging.
        limit = threading.Timer(30, self.stop, [process])
        limit.start()
        self.addCleanup(process.communicate)
        self.addCleanup(self.stop, process)
        self.addCleanup(limit.cancel)
        return process

    def stop(self, process):
        if process.poll() is None:
            os.killpg(process.pid, signal.SIGKILL)

    def shuts_down(self, udid):
        """Another task's simulator shuts down, while no command here changes the list."""
        with open(self.list_file) as f:
            self.reads(f.read().replace(f"({udid}) (Booted)", f"({udid}) (Shutdown)"))

    def boots(self):
        return [line.split()[2] for line in self.changes().splitlines() if line.startswith("simctl boot ")]

    def assert_ends(self, process):
        """Closes the program's input, so it ends, and checks the command ended well."""
        errors = process.communicate(timeout=60)[1]
        self.assertEqual(process.returncode, 0, errors)

    def test_a_third_run_waits_while_two_run_and_starts_when_one_ends(self):
        self.reads(LINE_LIST)
        first = self.start("run", OPEN_ID, "--device", "iPad Pro 11-inch (M5)", *self.PROGRAM)
        self.assertEqual(first.stdout.readline(), "started\n")
        second = self.start("run", BUSY_ID, *self.PROGRAM)
        self.assertEqual(second.stdout.readline(), "started\n")
        third = self.start("run", TASK, *self.PROGRAM)
        self.assertEqual(third.stderr.readline(),
                         "waiting in line: at most 2 task simulators run at once on this Mac, and these are running: "
                         f"PL-{OPEN_ID} iPad Pro 11-inch (M5), PL-{BUSY_ID} iPhone 18 Pro\n")
        self.assertEqual(self.boots(), [OPEN_UDID, BUSY_UDID])
        self.assert_ends(first)
        self.assertEqual(third.stdout.readline(), "started\n")
        marks = self.changes().splitlines()
        self.assertLess(marks.index(f"simctl shutdown {OPEN_UDID}"), marks.index(f"simctl boot {UDID}"))
        self.assertNotIn(f"simctl shutdown {BUSY_UDID}", marks)
        self.assert_ends(second)
        self.assert_ends(third)

    def test_runs_in_the_line_start_one_at_a_time_in_the_order_they_came(self):
        self.reads(booted(OPEN_UDID, BUSY_UDID))
        front = self.start("run", TASK, *self.PROGRAM)
        self.assertIn("these are running", front.stderr.readline())
        line = [front]
        for task_id in (CLOSED_ID, LAST_ID):
            line.append(self.start("run", task_id, *self.PROGRAM))
            self.assertEqual(line[-1].stderr.readline(), "waiting in line: another run is ahead\n")
        # Two places come free one after the other, the third when the run at the front ends.
        for place, frees in enumerate((OPEN_UDID, BUSY_UDID, None)):
            if frees:
                self.shuts_down(frees)
            else:
                self.assert_ends(front)
            self.assertEqual(line[place].stdout.readline(), "started\n")
            self.assertEqual(self.boots(), [UDID, CLOSED_UDID, LAST_UDID][:place + 1])
        for process in line[1:]:
            self.assert_ends(process)

    def test_a_stopped_run_leaves_the_line_and_changes_nothing(self):
        self.reads(booted(OPEN_UDID, BUSY_UDID))
        front = self.start("run", TASK, *self.PROGRAM)
        self.assertIn("these are running", front.stderr.readline())
        behind = self.start("up", CLOSED_ID)
        self.assertIn("another run is ahead", behind.stderr.readline())
        os.killpg(front.pid, signal.SIGTERM)
        self.assertEqual(front.wait(timeout=60), -signal.SIGTERM)
        self.assertEqual(self.changes(), "")
        self.assertIn("these are running", behind.stderr.readline())
        self.shuts_down(OPEN_UDID)
        self.assertEqual(behind.stdout.readline(), f"{CLOSED_UDID}\n")
        self.assertEqual(self.boots(), [CLOSED_UDID])
        self.assert_ends(behind)

    def test_up_waits_too_unless_its_simulator_already_runs(self):
        self.reads(booted(OPEN_UDID, BUSY_UDID))
        waiting = self.start("up", TASK)
        self.assertIn("these are running", waiting.stderr.readline())
        result = self.run_script("up", "--task", BUSY_ID)
        self.assertEqual((result.returncode, result.stdout), (0, f"{BUSY_UDID}\n"), result.stderr)
        self.assertNotIn("waiting", result.stderr)
        self.assertEqual(self.boots(), [])

    def test_the_gates_simulators_take_no_place(self):
        self.reads(booted(OPEN_UDID, "834A1AC5-C8C5-4557-BAE7-C074F6A24F18", "1DC11047-7A63-4FEF-B759-268D230A24BC"))
        result = self.run_script("up")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertNotIn("waiting", result.stderr)

    def test_a_closed_tasks_simulator_gives_up_its_place(self):
        for task_id in (OPEN_ID, BUSY_ID, LAST_ID):
            os.makedirs(os.path.join(self.home, "Library", "Application Support", "infinitary", "worktrees", task_id))
        self.reads(booted(OPEN_UDID, CLOSED_UDID))
        result = self.run_script("up")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertNotIn("waiting", result.stderr)
        self.assertEqual(self.changes().splitlines()[:3],
                         [f"simctl shutdown {CLOSED_UDID}", f"simctl delete {CLOSED_UDID}", f"simctl boot {UDID}"])

    def test_a_running_simulator_the_list_left_out_keeps_its_place(self):
        # Under heavy load simctl can leave a simulator out of its list; its record in the device set still says it runs.
        self.record(OPEN_UDID, f"PL-{OPEN_ID} iPad Pro 11-inch (M5)", 3)
        self.reads("".join(line for line in booted(BUSY_UDID).splitlines(True) if OPEN_UDID not in line))
        waiting = self.start("up", TASK)
        self.assertIn(f"PL-{OPEN_ID} iPad Pro 11-inch (M5)", waiting.stderr.readline())
        self.assertEqual(self.changes(), "")

    def test_a_list_that_cannot_be_read_keeps_a_waiting_run_in_the_line(self):
        self.reads(booted(OPEN_UDID, BUSY_UDID))
        waiting = self.start("run", TASK, *self.PROGRAM)
        self.assertIn("these are running", waiting.stderr.readline())
        self.reads("")
        self.assertIn("could not read the simulator list", waiting.stderr.readline())
        self.assertEqual(self.changes(), "")
        self.reads(booted(BUSY_UDID))
        self.assertEqual(waiting.stdout.readline(), "started\n")
        self.assert_ends(waiting)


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


class BootedBetweenRuns(TwoAtOnce):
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


class PlaceBeforeTheMacsLine(TwoAtOnce):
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
             f"simctl bootstatus {UDID} -b", f"simctl bootstatus {UDID} -b",
             f"simctl uninstall {UDID} com.rojcarranza.praiselineup", f"xcodebuild -destination id={UDID}"],
        )


if __name__ == "__main__":
    unittest.main()
