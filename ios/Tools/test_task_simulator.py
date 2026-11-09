#!/usr/bin/env python3
"""Tests for how task_simulator.sh reads the simulator list (issue #137).

Intent (issue #137): `task_simulator.sh up`, `down` and `delete` stop with an error when the simulator list cannot
be read, instead of acting as if the task's simulator did not exist. Under heavy load `down` printed
"no simulator named PE-<id> iPhone 18 Pro" and exited 0 while the simulator's record in the device set still read
booted, so it stayed booted; `up` would have made a second simulator with the same name.

Each test runs the script with a stand-in xcrun on PATH and a scratch HOME whose device set holds the records, so no
real simulator is read, booted, shut down or deleted. The lists below are copied from readings of
`xcrun simctl list devices` on Xcode 27.2, cut to a few lines; the records have the keys and form of a real
device.plist. Run with: python3 ios/Tools/test_task_simulator.py
"""

import os
import plistlib
import subprocess
import tempfile
import unittest
from datetime import datetime, timezone

TOOLS = os.path.dirname(os.path.abspath(__file__))
SCRIPT = os.path.join(TOOLS, "task_simulator.sh")

TASK = "5ca1ab1e"
NAME = f"PE-{TASK} iPhone 18 Pro"
UDID = "8103A495-CFBE-40FF-89D0-418FE5CE2685"
NEW_UDID = "DB7A6BAA-A1E6-4D67-8D06-FF3866FE0148"

# A full reading with the task's simulator booted (simctl ends each device line with a space).
LIST_BOOTED = f"""== Devices ==
-- iOS 27.0 --
    iPhone 18 Pro (A925741C-8F0D-47ED-8031-5527B831ECCD) (Shutdown)
    {NAME} ({UDID}) (Booted)
    PE-9fd58f4a iPhone 18 Pro (6A537B22-3A99-489B-985F-7CA842899011) (Shutdown)
-- iOS 27.2 --
    PE-gate iPhone 18 Pro (834A1AC5-C8C5-4557-BAE7-C074F6A24F18) (Shutdown)
"""
# The same Mac's reading without the task's simulator.
LIST_WITHOUT = """== Devices ==
-- iOS 27.0 --
    iPhone 18 Pro (A925741C-8F0D-47ED-8031-5527B831ECCD) (Shutdown)
    PE-9fd58f4a iPhone 18 Pro (6A537B22-3A99-489B-985F-7CA842899011) (Shutdown)
-- iOS 27.2 --
    PE-gate iPhone 18 Pro (834A1AC5-C8C5-4557-BAE7-C074F6A24F18) (Shutdown)
"""
# What simctl prints, with exit 0, for a device set it reads no simulators from.
LIST_NO_DEVICES = """== Devices ==
-- iOS 27.0 --
-- iOS 27.1 --
-- iOS 27.2 --
-- iOS 27.2 --
"""

XCRUN = """#!/bin/sh
# Stands in for xcrun simctl: prints $PE_LIST for `simctl list devices` (or fails as simctl does when
# $PE_LIST_STATUS is set), and notes every other simctl command in $PE_MARKS.
case "$1 $2 $3" in
  "simctl list devices")
    if [ -n "$PE_LIST_STATUS" ]; then
      echo "Provided set path does not exist: $HOME/Library/Developer/CoreSimulator/Devices" >&2
      exit "$PE_LIST_STATUS"
    fi
    cat "$PE_LIST"
    exit 0 ;;
  "simctl list devicetypes")
    echo "iPhone 18 Pro (com.apple.CoreSimulator.SimDeviceType.iPhone-18-Pro)"
    echo "iPhone 18 Pro Max (com.apple.CoreSimulator.SimDeviceType.iPhone-18-Pro-Max)"
    exit 0 ;;
esac
echo "$*" >> "$PE_MARKS"
case "$1 $2" in
  "simctl create") echo "$PE_NEW_UDID" ;;
  "simctl spawn") case "$*" in *"launchctl print"*) exit 1 ;; esac ;;
esac
exit 0
"""


class TaskSimulatorList(unittest.TestCase):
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
            PE_MARKS=self.marks,
            PE_LIST=self.list_file,
            PE_NEW_UDID=NEW_UDID,
        )
        self.env.pop("PE_LIST_STATUS", None)

    def reads(self, text):
        with open(self.list_file, "w") as f:
            f.write(text)

    def list_fails(self):
        self.env["PE_LIST_STATUS"] = "1"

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

    def run_script(self, command):
        return subprocess.run(
            ["sh", SCRIPT, command, "--task", TASK], env=self.env, capture_output=True, text=True, timeout=60
        )

    def changes(self):
        with open(self.marks) as f:
            return f.read()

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


if __name__ == "__main__":
    unittest.main()
