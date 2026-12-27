#!/usr/bin/env python3
"""Tests for the UI test minutes in nightly_ui_tests.sh (ui_minutes.py): the speed tests a change runs by themselves count toward its
150 minutes, and a full run stops a hung UI test and says in its summary when its UI tests took longer than the saved ones.

Intent (issue #1298): "A change's UI and speed tests can no longer pass 2 h 30 min unseen", "A hung test stops after 10 minutes" and
"The nightly summary compares its UI total with the saved one and reports growth over 10 percent". A speed stage limited to some
journeys counts those alone (issue #1294).
The runs use the scratch checkouts and stand-ins of test_nightly_stop.py. Run with: python3 ios/Tools/test_nightly_ui_minutes.py
"""
import json
import os
import subprocess
import unittest

import test_nightly_stop as stop
import ui_minutes

TESTS = ("PerformanceUITests.swift", "UITestCase.swift", "TwoDeviceJourney.swift")
# xcodebuild as the other stand-ins have it, noting its arguments; its UI stages write the finished line of a long test.
XCODEBUILD = stop.BOOTING_XCODEBUILD.replace("case $stage in\n", '''echo "$stage args: $*" >> "$PL_MARKS"
case $stage in ui-*) echo "Test Case '-[PraiseLineupUITests.StageModeUITests testStageMode]' passed ($PL_UI_SECONDS seconds)." ;; esac
case $stage in
''', 1)


def app_file(path):
    with open(os.path.join(ui_minutes.ROOT, path), encoding="utf-8") as f:
        return f.read()


class ScratchRun(stop.ScratchCheckouts):
    xcodebuild = XCODEBUILD
    xcrun = stop.XCRUN_BUNDLES
    app_files = {**{f"ios/PraiseLineupUITests/{name}": app_file(f"ios/PraiseLineupUITests/{name}") for name in TESTS},
                 "ios/Tools/speed_baseline.py": stop.SPEED_CHECK, "ios/Tools/with_local_server.sh": stop.LOCAL_SERVER}

    def arguments(self, stage):
        return next(m for m in self.marks_seen() if m.startswith(stage + " args: "))


class SpeedTestsOfAChange(ScratchRun):
    def speed(self, *journeys):
        return subprocess.run(["/bin/sh", os.path.join(self.app, "ios/Tools/nightly_ui_tests.sh"), "--here", "--only", "speed", *journeys, "--no-post"],
                              env=self.env, capture_output=True, text=True, timeout=180)

    def test_they_count_toward_its_limit(self):
        done = self.speed()
        self.assertEqual(done.returncode, 0, done.stdout + done.stderr)
        with open(ui_minutes.tally(self.app).path) as f:
            runs = json.load(f)["runs"]
        # The first run takes the Debug build's three tests, the second the Speed build's seven.
        self.assertEqual([(r["tests"], r["spent"] is not None) for r in runs], [(3, True), (7, True)])

    def used(self, minutes):
        change = ui_minutes.tally(self.app)
        run_id, _ = change.ask("iphone", ["StageModeUITests/testStageMode"], 0, os.getpid())
        with change.held() as data:
            data["runs"][0]["since"] -= minutes * 60
        change.end(run_id)

    def test_they_are_refused_over_it_before_anything_is_built(self):
        self.used(140)
        done = self.speed()
        self.assertEqual(done.returncode, 3, done.stdout + done.stderr)
        self.assertIn("refused. This run plans 10 tests on the iPhone", done.stderr)
        self.assertEqual(self.marks_seen(), [])
        self.assertFalse(os.path.exists(os.path.join(self.home, "runs")))

    def test_one_listed_journey_still_fits_where_all_ten_do_not(self):
        self.used(140)
        done = self.speed("--speed-journeys", "testSongEditorChartTyping")
        self.assertEqual(done.returncode, 0, done.stdout + done.stderr)
        with open(ui_minutes.tally(self.app).path) as f:
            self.assertEqual([r["tests"] for r in json.load(f)["runs"][1:]], [1])


class UIStagesOfAFullRun(ScratchRun):
    only = "phones ipad"

    def test_a_hung_ui_test_is_stopped_and_only_the_device_that_grew_is_reported(self):
        # The saved iPad total is under two thirds of this, and the iPhone's over a tenth more than half of it.
        saved = ui_minutes.read_times(os.path.join(ui_minutes.ROOT, ui_minutes.TIMES))[ui_minutes.FULL_RUN][0]
        self.assertLess(saved["ipad"] * 1.1, saved["iphone"])
        status, out = self.finish(self.start(dict(self.env, PL_UI_SECONDS=f"{saved['iphone']}.0")), timeout=180)
        self.assertEqual(status, 0, out)
        for stage in ("ui-iphone", "ui-ipad"):
            self.assertIn(" -test-timeouts-enabled YES -default-test-execution-time-allowance 600 ", self.arguments(stage))
        self.assertNotIn("-test-timeouts-enabled", self.arguments("build"))
        with open(os.path.join(self.run_folder(), "summary.md")) as f:
            text = f.read()
        self.assertIn("UI tests on the iPad took ", text)
        self.assertNotIn("UI tests on the iPhone took ", text)


if __name__ == "__main__":
    unittest.main()
