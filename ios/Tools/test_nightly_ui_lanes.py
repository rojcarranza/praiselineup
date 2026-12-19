#!/usr/bin/env python3
"""Tests for the order of the iPhone and iPad UI stages in nightly_ui_tests.sh (PLS-1154).

Intent (PLS-1154, the goal: "Make PraiseLineup's UI tests pass under load in the nightly ... first try running the nightly's iPhone and
iPad UI lanes one after the other"): side by side on a Mac still loaded from the Thread Sanitizer stages, single accessibility snapshots
of the iPad's stage stalled 37 to 40 s and ended two iPad tests in "Timed out while evaluating UI query". So by default the iPad's
stage starts, and boots and settles its clone, only after the iPhone's has ended; a stop still records both stages; and
PL_NIGHTLY_UI_LANES=together keeps the side by side shape, which test_nightly_stop.py checks.
The run uses the scratch checkouts and stand-ins of test_nightly_stop.py. Run with: python3 ios/Tools/test_nightly_ui_lanes.py
"""
import os
import signal
import unittest

import test_nightly_stop as stop


class UIStagesOneAfterTheOther(stop.UIStagesSideBySide):
    """Intent (PLS-1154): by default the iPhone's UI stage ends before the iPad's starts, so the Mac is never loaded by both at once;
    side by side, single accessibility snapshots of the iPad's stalled for 37 to 40 s and two iPad tests timed out."""

    def setUp(self):
        super().setUp()
        del self.env["PL_NIGHTLY_UI_LANES"]
        del self.env["PL_NIGHTLY_UI_WORKERS"]

    def test_the_ipad_stage_starts_after_the_iphone_stage_ended_and_both_pass(self):
        status, out = self.finish(self.start(self.env))
        self.assertEqual([r[:2] for r in self.stages()], [[stop.UI_ROWS[0], "passed"], [stop.UI_ROWS[2], "passed"]], out)
        marks = self.marks_seen()
        self.assertLess(marks.index("ui-iphone ended"), marks.index("ui-ipad started"), marks)
        self.assertEqual(status, 0, out)

    def test_a_stop_while_the_iphone_stage_runs_records_both_stages(self):
        proc = self.start(dict(self.env, PL_UI_WORKS_FOR="60"))
        stop.wait_for_mark(self, self.marks, "ui-iphone started", proc)
        os.kill(proc.pid, signal.SIGTERM)
        status, out = self.finish(proc, timeout=180)
        self.assertNotEqual(status, 0)
        rows = self.stages()
        self.assertEqual([r[:2] for r in rows], [[stop.UI_ROWS[0], "failed"], [stop.UI_ROWS[2], "failed"]], out)
        self.assertNotIn("ui-ipad started", self.marks_seen())
        self.assert_nothing_left(proc)


class IPadCloneBootsAfterTheIPhoneStage(stop.ScratchCheckouts):
    only = "live journey speed tsan phones ipad"
    maxDiff = None
    xcodebuild = stop.BOOTING_XCODEBUILD
    xcrun = stop.XCRUN_BUNDLES
    app_files = {"ios/Tools/with_local_server.sh": stop.LOCAL_SERVER, "ios/Tools/tsan_unit_tests.sh": stop.APP_TSAN_NOTING_BOOTED,
                 "ios/Tools/speed_baseline.py": stop.SPEED_CHECK, "ios/PraiseLineupUITests/TwoDeviceJourney.swift": stop.JOURNEY_SOURCE}

    def booted_at(self):
        return {m.split(", booted: ")[0]: m.split(", booted: ")[1].split() for m in self.marks_seen() if ", booted: " in m}

    def test_by_default_the_ipad_clone_is_booted_only_after_the_iphone_stage_ended(self):
        status, out = self.finish(self.start(self.env), timeout=180)
        booted = self.booted_at()
        self.assertEqual(booted["ui-iphone started"], ["iphone"], out)
        self.assertEqual(booted["ui-ipad started"], ["ipad"], "the iPhone's clone was still booted when the iPad's stage started")
        self.assertEqual(status, 0, out)


if __name__ == "__main__":
    unittest.main()
