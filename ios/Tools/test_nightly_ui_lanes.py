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
import time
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
        status, out = self.finish(self.start(self.env), timeout=180)
        self.assertEqual([r[:2] for r in self.stages()], [[stop.UI_ROWS[0], "passed"], [stop.UI_ROWS[2], "passed"]], out)
        marks = self.marks_seen()
        self.assertLess(marks.index("ui-iphone ended"), marks.index("ui-ipad started"), marks)
        self.assertEqual(status, 0, out)

    def test_only_the_iphone_stage_compares_the_screenshot_harnesses_with_their_approved_pictures(self):
        """Intent (PLS-1233, the captain's choice): the nightly's iPhone stage checks the approved pictures; the iPad has none."""
        status, out = self.finish(self.start(self.env), timeout=180)
        marks = self.marks_seen()
        self.assertIn("ui-iphone shots: check", marks, out)
        self.assertIn("ui-ipad shots: none", marks, out)
        self.assertEqual(status, 0, out)

    def test_a_stop_while_the_iphone_stage_runs_records_both_stages(self):
        proc = self.start(dict(self.env, PL_UI_WORKS_FOR="60"))
        stop.wait_for_mark(self, self.marks, "ui-iphone started", proc, wait=120)
        os.kill(proc.pid, signal.SIGTERM)
        status, out = self.finish(proc, timeout=180)
        self.assertNotEqual(status, 0)
        rows = self.stages()
        self.assertEqual([r[:2] for r in rows], [[stop.UI_ROWS[0], "failed"], [stop.UI_ROWS[2], "failed"]], out)
        self.assertNotIn("ui-ipad started", self.marks_seen())
        self.assertEqual(rows[1][5], "stopped before it started, while the stage before it ran: stopped by SIGTERM while it ran; it wrote no ui-ipad.log")
        self.assertFalse(os.path.exists(os.path.join(self.run_folder(), "ui-ipad.log")))
        with open(os.path.join(self.run_folder(), "run.log")) as f:
            self.assertNotIn("UI suites, iPad Pro 11-inch: started", f.read(), "the iPad's stage was logged as started while it waited")
        self.assert_nothing_left(proc)

    def test_the_iphone_stage_using_the_night_up_leaves_the_ipad_stage_no_time_and_the_run_ends_in_its_limit(self):
        # The deadline falls 120 seconds after the start, and the end after it has 180 seconds, so the checkouts and clones before the UI stages and the cleanup after have room on a loaded Mac; the
        # stand-in iPhone stage works on for 240, as a real one does for hours (PLS-1158).
        total, reserve = 300, 180
        started = time.monotonic()
        proc = self.start(dict(self.env, PL_UI_WORKS_FOR="240", PL_NIGHTLY_TOTAL_LIMIT=str(total), PL_NIGHTLY_END_RESERVE=str(reserve)))
        status, out = self.finish(proc, timeout=total + 60)
        self.assertLess(time.monotonic() - started, total, "the run did not end before its total limit")
        rows = self.stages()
        self.assertEqual([r[:2] for r in rows], [[stop.UI_ROWS[0], "failed"], [stop.UI_ROWS[2], "failed"]], out)
        self.assertIn("the stage hit its time limit and was stopped", rows[0][5])
        self.assertIn("no time was left before the run's total limit", rows[1][5])
        self.assertNotEqual(status, 0)
        self.assert_nothing_left(proc)

    def test_a_stop_in_the_iphone_local_server_pass_records_that_pass_and_the_ipad_stage(self):
        proc = self.start(dict(self.env, PL_NIGHTLY_UI_WORKERS="2", PL_UI_SERVER_WORKS_FOR="60"))
        stop.wait_for_mark(self, self.marks, "ui-iphone-server started", proc, wait=120)
        os.kill(proc.pid, signal.SIGTERM)
        status, out = self.finish(proc, timeout=180)
        self.assertNotEqual(status, 0)
        rows = self.stages()
        self.assertEqual([r[:2] for r in rows], [[stop.UI_ROWS[0], "passed"], [stop.UI_ROWS[1], "failed"], [stop.UI_ROWS[2], "failed"]], out)
        self.assertEqual(rows[1][5], "stopped by SIGTERM while it ran; see ui-iphone-server.log")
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
