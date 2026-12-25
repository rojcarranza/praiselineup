#!/usr/bin/env python3
"""Tests for a test process that died in a stage xcodebuild passed.

Intent (issue #1330): each stage of the full run that runs the app's tests with xcodebuild fails when a process ended in a crash and
xcodebuild recorded no failed test for it, not only the race-check stage (test_sanitizer_crash.py owns that one).

The logs are excerpts of real ones, Xcode 27.3 on an iPhone simulator, 25 December 2026, each from a temporary test that was not kept:
a unit test class and a UI test class that trapped once in their class setUp, which xcodebuild passed with exit 0, and a UI test that
trapped the test runner, which xcodebuild recorded. The bundle summaries are those runs' own.
Run with: python3 ios/Tools/test_nightly_uncounted_crash.py
"""

import itertools
import json
import os
import subprocess
import sys
import tempfile
import unittest
from unittest import mock

import nightly_summary
import speed_baseline
import test_nightly_stop as stop

TOOLS = os.path.dirname(os.path.abspath(__file__))

UNIT_CRASH_PASSED = """Test Suite 'TemporaryCrashXCTests' started at 2026-12-25 14:19:07.674.
PraiseLineupTests/TemporaryCrashTests.swift:23: Fatal error: temporary unit trap before any test started

Restarting after unexpected exit, crash, or test timeout; summary will include totals from previous launches.

Test Suite 'TemporaryCrashXCTests' started at 2026-12-25 14:19:12.259.
Test Case '-[PraiseLineupTests.TemporaryCrashXCTests testNothing]' started.
Test Case '-[PraiseLineupTests.TemporaryCrashXCTests testNothing]' passed (0.001 seconds).
\t Executed 1 test, with 0 failures (0 unexpected) in 0.001 (0.003) seconds

** TEST EXECUTE SUCCEEDED **
"""
RUNNER_CRASH_PASSED = """PraiseLineupUITests/TemporaryCrashUITests.swift:10: Fatal error: temporary runner trap before any test started

Restarting after unexpected exit, crash, or test timeout; summary will include totals from previous launches.

\t Executed 1 test, with 0 failures (0 unexpected) in 16.504 (16.506) seconds

** TEST EXECUTE SUCCEEDED **
"""
RUNNER_CRASH_RECORDED = """Test Case '-[PraiseLineupUITests.TemporaryCrashUITests testTheRunnerTrapsOnce]' started.
PraiseLineupUITests/TemporaryCrashUITests.swift:14: Fatal error: temporary runner trap

Restarting after unexpected exit, crash, or test timeout; summary will include totals from previous launches.

Failing tests:
\tTemporaryCrashUITests.testTheRunnerTrapsOnce()

** TEST EXECUTE FAILED **
"""
PASSED_BUNDLE = {"result": "Passed", "passedTests": 1, "failedTests": 0, "skippedTests": 0, "testFailures": []}
RECORDED_BUNDLE = {"result": "Failed", "passedTests": 1, "failedTests": 1, "skippedTests": 0, "testFailures": [
    {"failureText": "Crash: PraiseLineupUITests-Runner at _XCTRunnerRunTests", "testName": "testTheRunnerTrapsOnce()",
     "testIdentifierString": "TemporaryCrashUITests/testTheRunnerTrapsOnce()", "targetName": "PraiseLineupUITests"}]}
UNCOUNTED = "ended in a crash that xcodebuild counted as no failed test"

# xcrun for the whole script: the simulator stand-in of test_nightly_stop.py, a bundle summary that passed, and no speed measurements.
XCRUN = """#!/bin/sh
if [ "$1" = xcresulttool ]; then
  case " $* " in
    *" metrics "*) echo '[]' ;;
    *) echo '%s' ;;
  esac
  exit 0
fi
exec "$(dirname "$0")/xcrun-devices" "$@"
""" % json.dumps(PASSED_BUNDLE)
# xcodebuild: the build passes; every test run lost a process and still ends as a passing one, exit 0.
XCODEBUILD = """#!/bin/sh
for a; do [ "$a" = build-for-testing ] && { echo '** TEST BUILD SUCCEEDED **'; exit 0; }; done
cat <<'LOG'
%sLOG
""" % UNIT_CRASH_PASSED


def row(log_text, status, expected, bundle):
    """The row nightly_summary.py writes for an xcodebuild stage with this log and result bundle."""
    with tempfile.TemporaryDirectory() as tmp:
        log = os.path.join(tmp, "live-sync.log")
        stop.write(log, log_text)
        stop.write(os.path.join(tmp, "xcrun"), "#!/bin/sh\ncat \"$PL_SUMMARY_JSON\"\n")
        stop.write(os.path.join(tmp, "summary.json"), json.dumps(bundle))
        env = dict(os.environ, PATH=tmp + ":" + os.environ["PATH"], PL_SUMMARY_JSON=os.path.join(tmp, "summary.json"))
        env.pop("PL_NIGHTLY_FAILURES", None)
        out = subprocess.run([sys.executable, "-I", os.path.join(TOOLS, "nightly_summary.py"), "row", "Live sync tests",
                              os.path.join(tmp, "live-sync.xcresult"), log, str(status), str(expected)],
                             capture_output=True, text=True, check=True, env=env).stdout
    return out.rstrip("\n").split("\t")


class StageRow(unittest.TestCase):
    def test_a_crash_xcodebuild_did_not_count_fails_the_stage_and_says_why(self):
        # The counts a stage expects: any number (the UI suites), all that ran (live sync), exactly one (a journey phase).
        for name, log in (("unit test", UNIT_CRASH_PASSED), ("UI test runner", RUNNER_CRASH_PASSED)):
            for expected in (0, -1, 1):
                with self.subTest(name, expected=expected):
                    _, result, passed, failed, _, detail = row(log, 0, expected, PASSED_BUNDLE)
                    self.assertEqual((result, passed, failed), ("failed", "1", "0"))
                    self.assertIn(UNCOUNTED, detail)
                    self.assertIn("live-sync.log", detail)

    def test_a_crash_xcodebuild_counted_keeps_naming_its_test(self):
        _, result, _, _, _, detail = row(RUNNER_CRASH_RECORDED, 65, 0, RECORDED_BUNDLE)
        self.assertEqual(result, "failed")
        self.assertEqual(detail, "testTheRunnerTrapsOnce(): Crash: PraiseLineupUITests-Runner at _XCTRunnerRunTests")


class EveryVerdict(unittest.TestCase):
    """The rule: a stage that runs xcodebuild passes only when its logs show no test process started again, and such a log changes no
    other verdict. Every combination below, run on the real row and speed check; only the reading of result bundles is stood in for."""

    def test_every_row_of_an_xcodebuild_stage(self):
        with tempfile.TemporaryDirectory() as tmp, mock.patch.dict(os.environ):
            os.environ.pop("PL_NIGHTLY_FAILURES", None)
            clean, died = os.path.join(tmp, "clean.log"), os.path.join(tmp, "died.log")
            stop.write(clean, "** TEST EXECUTE SUCCEEDED **\n")
            stop.write(died, RUNNER_CRASH_PASSED)
            for status, passed, failed, skipped, expected, log in itertools.product(
                    (0, 65), (0, 1, 2), (0, 1), (0, 1), (0, -1, 1), (clean, died)):
                bundle = {"passedTests": passed, "failedTests": failed, "skippedTests": skipped, "testFailures": []}
                with mock.patch.object(nightly_summary, "summary", lambda path: bundle):
                    verdict = nightly_summary.row("stage", "stage.xcresult", log, status, expected)[1]
                counts = {0: passed > 0, -1: passed > 0 and skipped == 0, 1: passed == 1 and skipped == 0}[expected]
                good = log == clean and status == 0 and failed == 0 and counts
                self.assertEqual(verdict, "passed" if good else "failed", (status, passed, failed, skipped, expected, log))

    def test_every_speed_row(self):
        with open(os.path.join(TOOLS, "speed_baseline.json")) as f:
            saved = json.load(f)
        at_baseline = {name: {"median": each["median"], "unit": each["unit"]} for name, each in saved.items()}
        too_slow = dict(at_baseline, **{"Stage opening": {"median": saved["Stage opening"]["median"] * 2, "unit": "s"}})
        with tempfile.TemporaryDirectory() as tmp:
            clean, died = os.path.join(tmp, "clean.log"), os.path.join(tmp, "died.log")
            stop.write(clean, "** TEST EXECUTE SUCCEEDED **\n")
            stop.write(died, UNIT_CRASH_PASSED)
            for status, found, first, second in itertools.product((0, 65), (at_baseline, too_slow), (clean, died), (clean, died)):
                with mock.patch.object(speed_baseline, "measurements", lambda paths: found):
                    verdict = speed_baseline.check("speed.xcresult", os.path.join(TOOLS, "speed_baseline.json"), str(status), "",
                                                   first, second)[1]
                good = status == 0 and found is at_baseline and first == clean and second == clean
                self.assertEqual(verdict, "passed" if good else "failed", (status, found is at_baseline, first, second))


with open(os.path.join(TOOLS, "speed_baseline.py")) as source:
    SPEED_SCRIPT = source.read()
with open(os.path.join(TOOLS, "speed_baseline.json")) as source:
    SPEED_BASELINE = source.read()


class WholeRun(stop.ScratchCheckouts):
    """The script hands every test stage's log to whatever judges it: the live sync, speed and UI stages."""
    only = "live speed phones"
    xcodebuild = XCODEBUILD
    xcrun = XCRUN
    app_files = {"ios/Tools/with_local_server.sh": stop.LOCAL_SERVER, "ios/Tools/speed_baseline.py": SPEED_SCRIPT,
                 "ios/Tools/speed_baseline.json": SPEED_BASELINE}

    def test_every_xcodebuild_stage_fails_on_a_crash_it_did_not_count(self):
        status, out = self.finish(self.start(self.env))
        rows = self.stages()
        self.assertEqual([(r[0].split(":")[0], r[1]) for r in rows],
                         [("Live sync tests, iPhone 18 Pro", "failed"), ("Speed", "failed"), ("UI suites, iPhone 18 Pro", "failed")], out)
        for r in rows:
            self.assertIn(UNCOUNTED, r[5], r[0])
        self.assertTrue(rows[1][5].startswith("A test process"), "failures.tsv would cut the reason off the speed row")
        self.assertNotEqual(status, 0)


if __name__ == "__main__":
    unittest.main()
