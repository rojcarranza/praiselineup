#!/usr/bin/env python3
"""Tests that every simulator the scripts start for UI tests has a light or dark look stored (store_look.sh, issue #1443).

A simulator that starts with none ignores a UI test's switch to dark until it starts again, so the light and dark UI tests failed
on every new simulator. The tests run task_simulator.sh and nightly_ui_tests.sh with the stand-ins of their own tests, on a scratch
HOME. Run with: python3 ios/Tools/test_store_look.py
"""

import os
import plistlib
import re
import unittest

import test_nightly_stop as nightly
import test_task_simulator as simulators

STORED = os.path.join("data", "Library", "Preferences", "com.apple.uikitservices.userInterfaceStyleMode.plist")


class TaskSimulatorLook(simulators.TaskWorkingCopy):
    def looks(self):
        """The simulators that started with a stored look, and that look, 1 for light."""
        try:
            with open(self.marks + ".looks") as f:
                return f.read().splitlines()
        except FileNotFoundError:
            return []

    def shut_down_simulator(self, look=None):
        """The task's simulator, made before this start, with the given look stored or none."""
        stored = os.path.join(self.devices, simulators.UDID, STORED)
        os.makedirs(os.path.dirname(stored))
        if look is not None:
            with open(stored, "wb") as f:
                plistlib.dump({"UserInterfaceStyleMode": look}, f)
        self.reads(simulators.LIST_BOOTED.replace("(Booted)", "(Shutdown)"))

    def up(self):
        result = self.run_script("up")
        self.assertEqual(result.returncode, 0, result.stderr)

    def test_a_new_simulator_starts_with_the_light_look_stored(self):
        self.reads(simulators.LIST_WITHOUT)
        self.up()
        self.assertEqual(self.looks(), [f"{simulators.NEW_UDID} 1"])

    def test_a_simulator_made_without_a_stored_look_gets_one_before_its_next_start(self):
        self.shut_down_simulator()
        self.up()
        self.assertEqual(self.looks(), [f"{simulators.UDID} 1"])

    def test_a_stored_look_is_left_as_it_is(self):
        self.shut_down_simulator(look=2)
        self.up()
        self.assertEqual(self.looks(), [f"{simulators.UDID} 2"])


class FullRunCloneLook(nightly.UIStagesSideBySide):
    """The full run's bases are never booted and hold no look, so it stores one in each clone."""

    def setUp(self):
        super().setUp()
        self.env.update(HOME=os.path.join(self.tmp.name, "home"), PL_SCRATCH_HOME="1")

    def test_each_ui_stage_gets_a_clone_with_a_stored_look(self):
        status, out = self.finish(self.start(self.env))
        self.assertEqual(status, 0, out)
        marks = self.marks_seen()
        for stage in ("iphone", "ipad"):
            [args] = [m for m in marks if m.startswith(f"ui-{stage} args: ")]
            clone = re.search(r",id=([0-9A-F-]+)", args)[1]
            stored = os.path.join(self.env["HOME"], "Library/Developer/CoreSimulator/Devices", clone, STORED)
            self.assertTrue(os.path.isfile(stored), f"the {stage}'s clone has no stored look")


if __name__ == "__main__":
    unittest.main()
