#!/usr/bin/env python3
"""Tests for how task_simulator.sh reads the simulator list (issue #137).

Intent (issue #137): `task_simulator.sh up`, `down` and `delete` stop with an error when the simulator list cannot
be read, instead of acting as if the task's simulator did not exist. Under heavy load `down` printed
"no simulator named JB-<id> iPhone 18 Pro" and exited 0 while the simulator's record in the device set still read
booted, so it stayed booted; `up` would have made a second simulator with the same name.

Each test runs the script with a stand-in xcrun on PATH and a scratch HOME whose device set holds the records, so no
real simulator is read, booted, shut down or deleted. The lists below are copied from readings of
`xcrun simctl list devices` on Xcode 27.2, cut to a few lines; the records have the keys and form of a real
device.plist. Run with: python3 ios/Tools/test_task_simulator.py
"""

import os
import plistlib
import shutil
import subprocess
import tempfile
import unittest
from datetime import datetime, timezone

TOOLS = os.path.dirname(os.path.abspath(__file__))

TASK = "5ca1ab1e"
NAME = f"JB-{TASK} iPhone 18 Pro"
UDID = "8103A495-CFBE-40FF-89D0-418FE5CE2685"
NEW_UDID = "DB7A6BAA-A1E6-4D67-8D06-FF3866FE0148"

# A full reading with the task's simulator booted (simctl ends each device line with a space).
LIST_BOOTED = f"""== Devices ==
-- iOS 27.0 --
    iPhone 18 Pro (A925741C-8F0D-47ED-8031-5527B831ECCD) (Shutdown)
    {NAME} ({UDID}) (Booted)
    JB-9fd58f4a iPhone 18 Pro (6A537B22-3A99-489B-985F-7CA842899011) (Shutdown)
-- iOS 27.2 --
    JB-gate iPhone 18 Pro (834A1AC5-C8C5-4557-BAE7-C074F6A24F18) (Shutdown)
"""
# The same Mac's reading without the task's simulator.
LIST_WITHOUT = """== Devices ==
-- iOS 27.0 --
    iPhone 18 Pro (A925741C-8F0D-47ED-8031-5527B831ECCD) (Shutdown)
    JB-9fd58f4a iPhone 18 Pro (6A537B22-3A99-489B-985F-7CA842899011) (Shutdown)
-- iOS 27.2 --
    JB-gate iPhone 18 Pro (834A1AC5-C8C5-4557-BAE7-C074F6A24F18) (Shutdown)
"""
# What simctl prints, with exit 0, for a device set it reads no simulators from.
LIST_NO_DEVICES = """== Devices ==
-- iOS 27.0 --
-- iOS 27.1 --
-- iOS 27.2 --
-- iOS 27.2 --
"""

XCRUN = """#!/bin/sh
# Stands in for xcrun simctl: prints $JB_LIST for `simctl list devices` (or fails as simctl does when
# $JB_LIST_STATUS is set), and notes every other simctl command in $JB_MARKS.
case "$1 $2 $3" in
  "simctl list devices")
    if [ -n "$JB_LIST_STATUS" ]; then
      echo "Provided set path does not exist: $HOME/Library/Developer/CoreSimulator/Devices" >&2
      exit "$JB_LIST_STATUS"
    fi
    cat "$JB_LIST"
    exit 0 ;;
  "simctl list devicetypes")
    echo "iPhone 18 Pro (com.apple.CoreSimulator.SimDeviceType.iPhone-18-Pro)"
    echo "iPhone 18 Pro Max (com.apple.CoreSimulator.SimDeviceType.iPhone-18-Pro-Max)"
    exit 0 ;;
esac
echo "$*" >> "$JB_MARKS"
case "$1 $2" in
  "simctl create") echo "$JB_NEW_UDID" ;;
  "simctl spawn") case "$*" in *"launchctl print"*) exit 1 ;; esac ;;
esac
exit 0
"""


class ScratchSimulators(unittest.TestCase):
    """A stand-in xcrun on PATH and a scratch HOME whose device set holds the records."""

    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        bins = os.path.join(self.tmp.name, "bin")
        os.mkdir(bins)
        xcrun = os.path.join(bins, "xcrun")
        with open(xcrun, "w") as f:
            f.write(XCRUN)
        os.chmod(xcrun, 0o755)
        self.home = os.path.join(self.tmp.name, "home")
        self.devices = os.path.join(self.home, "Library", "Developer", "CoreSimulator", "Devices")
        os.makedirs(self.devices)
        self.marks = os.path.join(self.tmp.name, "marks.txt")
        open(self.marks, "w").close()
        self.list_file = os.path.join(self.tmp.name, "list.txt")
        self.env = dict(
            os.environ,
            PATH=bins + os.pathsep + os.environ["PATH"],
            HOME=self.home,
            JB_MARKS=self.marks,
            JB_LIST=self.list_file,
            JB_NEW_UDID=NEW_UDID,
        )
        for name in ("JB_LIST_STATUS", "NO_MISTAKES_GATE", "NM_HOME"):
            self.env.pop(name, None)

    def reads(self, text):
        with open(self.list_file, "w") as f:
            f.write(text)

    def list_fails(self):
        self.env["JB_LIST_STATUS"] = "1"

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

    def changes(self):
        with open(self.marks) as f:
            return f.read()

    def copy_scripts(self, tools):
        """Copies the script, and the two it runs on a new simulator, to tools; returns the script's path there."""
        os.makedirs(tools)
        for script in ("task_simulator.sh", "close_pasteboard_link.sh", "keep_keys_on_screen.sh"):
            shutil.copy(os.path.join(TOOLS, script), tools)
        return os.path.join(tools, "task_simulator.sh")


class TaskSimulatorList(ScratchSimulators):
    """The script as a crewmate's task runs it, from a copy in a scratch working copy: the gate runs these tests in its
    own run worktree, where the script in place would act for the gate run."""

    def setUp(self):
        super().setUp()
        self.script = self.copy_scripts(os.path.join(self.tmp.name, "clone", "ios", "Tools"))

    def run_script(self, command):
        return subprocess.run(
            ["sh", self.script, command, "--task", TASK], env=self.env, capture_output=True, text=True, timeout=60
        )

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
            made[:3],
            [
                f"simctl create {NAME} com.apple.CoreSimulator.SimDeviceType.iPhone-18-Pro "
                "com.apple.CoreSimulator.SimRuntime.iOS-27-0",
                f"simctl boot {NEW_UDID}",
                f"simctl bootstatus {NEW_UDID} -b",
            ],
        )


# A gate run (issue #174): a gate run's test agent ran `task_simulator.sh up` in its run worktree, which is on no branch,
# was told to pass --task, found a crewmate task's branch among the gate's branches and passed that task's id. It then
# installed and tested on the task's simulator while the task's own UI tests ran there, and ended the task's app mid-test.
# In a gate run the script now works only on the run's own simulator, JB-run <run id> <device>.

GATE_RUN = "01M711YREW16P80YAHGDBXNMJH"
LIVE_RUN = "01M713SZABT8PAW6WCHP9APERW"
FINISHED_RUN = "01M70ZXCRNYE374HQQ3867JXCM"
TASK_UDID = "D8D7DB79-72D6-4966-9A8E-BDE4F31F6DD1"
RUN_UDID = "4C0E2F61-5B7D-4E8A-9D3C-2A6F1B8E7D45"
LIVE_UDID = "9E3B5A12-7C4D-4F6E-8A1B-3D5C7E9F0A24"
FINISHED_UDID = "1F8D3C6A-2E4B-4A7D-9C5E-6B8A0D2F4E13"
RUN_NAME = f"JB-run {GATE_RUN} iPhone 18 Pro"

# A reading on the night of the issue: the task's simulator booted for its UI tests, another gate run's simulator in use,
# and the simulator of a run whose worktree the gate has since removed.
LIST_GATE = f"""== Devices ==
-- iOS 27.0 --
    iPhone 18 Pro (A925741C-8F0D-47ED-8031-5527B831ECCD) (Shutdown)
    JB-1be30764 iPhone 18 Pro ({TASK_UDID}) (Booted)
    JB-run {FINISHED_RUN} iPhone 18 Pro ({FINISHED_UDID}) (Booted)
    JB-run {LIVE_RUN} iPhone 18 Pro ({LIVE_UDID}) (Booted)
-- iOS 27.2 --
    JB-gate iPhone 18 Pro (834A1AC5-C8C5-4557-BAE7-C074F6A24F18) (Shutdown)
"""
LIST_GATE_WITH_OWN = LIST_GATE.replace("-- iOS 27.2 --", f"    {RUN_NAME} ({RUN_UDID}) (Booted)\n-- iOS 27.2 --")


class GateRunSimulator(ScratchSimulators):
    """The script as a gate agent runs it: from a run worktree, <gate home>/worktrees/<repository id>/<run id>,
    with the agent marker the gate sets, beside another run's worktree that is still there."""

    def setUp(self):
        super().setUp()
        runs = os.path.join(self.tmp.name, ".no-mistakes", "worktrees", "aa9c07fa040a")
        self.script = self.copy_scripts(os.path.join(runs, GATE_RUN, "ios", "Tools"))
        os.makedirs(os.path.join(runs, LIVE_RUN))
        self.env["NO_MISTAKES_GATE"] = "1"

    def run_gate(self, *args):
        return subprocess.run(["sh", self.script, *args], env=self.env, capture_output=True, text=True, timeout=60)

    def test_refuses_a_tasks_simulator_and_sweep(self):
        self.reads(LIST_GATE)
        for args in (("up", "--task", "1be30764"), ("down", "--task", "1be30764"), ("delete", "--task", "1be30764"),
                     ("sweep",)):
            with self.subTest(args=args):
                result = self.run_gate(*args)
                self.assertEqual(result.returncode, 2, result.stderr)
                self.assertIn(f"JB-run {GATE_RUN} <device>", result.stderr)
                self.assertEqual(self.changes(), "")

    def test_up_makes_and_boots_the_runs_own_simulator_and_deletes_a_finished_runs(self):
        self.reads(LIST_GATE)
        result = self.run_gate("up")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(result.stdout, f"{NEW_UDID}\n")
        self.assertEqual(
            self.changes().splitlines()[:5],
            [
                f"simctl shutdown {FINISHED_UDID}",
                f"simctl delete {FINISHED_UDID}",
                f"simctl create {RUN_NAME} com.apple.CoreSimulator.SimDeviceType.iPhone-18-Pro "
                "com.apple.CoreSimulator.SimRuntime.iOS-27-0",
                f"simctl boot {NEW_UDID}",
                f"simctl bootstatus {NEW_UDID} -b",
            ],
        )
        for untouched in (TASK_UDID, LIVE_UDID):
            self.assertNotIn(untouched, self.changes())

    def test_up_keeps_the_simulator_of_a_run_of_another_clones_gate(self):
        # A review of this change: a run of another clone's gate has its worktree under another repository's folder of
        # the gate, and up took it for finished and deleted its simulator while idle between two of its agent's commands.
        runs = os.path.dirname(os.path.dirname(os.path.dirname(os.path.dirname(self.script))))
        other_clone = os.path.join(os.path.dirname(runs), "5be1c0de9f42")
        os.makedirs(other_clone)
        shutil.move(os.path.join(runs, LIVE_RUN), other_clone)
        self.reads(LIST_GATE)
        result = self.run_gate("up")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertIn(f"simctl delete {FINISHED_UDID}", self.changes())
        for untouched in (TASK_UDID, LIVE_UDID):
            self.assertNotIn(untouched, self.changes())

    def test_down_and_delete_act_on_the_runs_own_simulator_only(self):
        self.reads(LIST_GATE_WITH_OWN)
        self.assertEqual(self.run_gate("down").returncode, 0)
        self.assertEqual(self.changes(), f"simctl shutdown {RUN_UDID}\n")
        open(self.marks, "w").close()
        self.assertEqual(self.run_gate("delete").returncode, 0)
        self.assertEqual(self.changes(), f"simctl shutdown {RUN_UDID}\nsimctl delete {RUN_UDID}\n")

    def test_marker_outside_a_run_worktree_deletes_no_other_runs_simulator(self):
        # A review found that the marker-only case took every other run's simulator for a finished run's.
        clone_dir = os.path.join(self.tmp.name, "elsewhere", "clone")
        ios_tools = os.path.join(clone_dir, "ios", "Tools")
        script = self.copy_scripts(ios_tools)
        self.reads(LIST_GATE)
        result = subprocess.run(["sh", script, "up"], env=self.env, capture_output=True, text=True, timeout=60)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(result.stdout, f"{NEW_UDID}\n")
        for untouched in (FINISHED_UDID, LIVE_UDID, TASK_UDID):
            self.assertNotIn(untouched, self.changes())


if __name__ == "__main__":
    unittest.main()
