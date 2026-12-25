#!/usr/bin/env python3
"""Tests for the full run's second pass of the chart fit test that takes a sample of the songs under the Thread Sanitizer.

Intent (the owner's ask to make the CI much faster, and their yes to narrowing this one test under the Thread Sanitizer): the full run
also runs it on every song as an ordinary test, a failure of either fails the run, and the summary names both.
"""
import json
import os
import sys
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import test_nightly_stop as stop  # noqa: E402

SANITIZED = "App unit tests, Thread Sanitizer"
ORDINARY = "Chart fit on every song, no sanitizer"
SERVER = "Server tests, Thread Sanitizer"
TEST = "testAutoNeverNeedsMorePagesThanOneColumnAndNeverBreaksAWordOnEveryMeasuredScreen"

# The build passes. The chart pass notes what it was asked to run and leaves a result bundle holding $PL_CHART_SUMMARY.
XCODEBUILD = """#!/bin/sh
bundle=""; prev=""; action=""
for a; do
  [ "$prev" = -resultBundlePath ] && bundle=$a
  case $a in build-for-testing|test-without-building) action=$a ;; esac
  prev=$a
done
if [ "$(basename "$bundle")" = chart-fit.xcresult ]; then
  echo "chart-fit: $action slow=${TEST_RUNNER_PL_SLOW_TESTS:-unset} $*" >> "$PL_MARKS"
  mkdir -p "$bundle"; cp "$PL_CHART_SUMMARY" "$bundle/summary.json"
  exit "${PL_CHART_EXIT:-0}"
fi
[ -n "${PL_BUILD_FAILS:-}" ] && exit 65
echo '** TEST BUILD SUCCEEDED **'
"""
# xcresulttool's summary of the real test, run alone (Xcode 27.3).
PASSED = {"passedTests": 1, "failedTests": 0, "skippedTests": 0, "testFailures": []}
SKIPPED = {"passedTests": 0, "failedTests": 0, "skippedTests": 1, "testFailures": []}
FAILED = {"passedTests": 0, "failedTests": 1, "skippedTests": 0, "testFailures": [{
    "failureText": 'XCTAssertEqual failed: ("1") is not equal to ("0") - a word breaks: Amazing Grace',
    "targetName": "PraiseLineupTests", "testIdentifierString": f"ChartFitTests/{TEST}()", "testName": f"{TEST}()"}]}
SANITIZED_FAILS = "#!/bin/sh\necho 'WARNING: ThreadSanitizer: data race'\nexit 65\n"


class ChartFitPass(stop.ScratchCheckouts):
    only = "tsan"
    xcodebuild = XCODEBUILD
    xcrun = stop.SANITIZER_XCRUN

    def run_with(self, summary, **env):
        path = os.path.join(self.tmp.name, "chart.json")
        with open(path, "w") as f:
            json.dump(summary, f)
        status, out = self.finish(self.start(dict(self.env, PL_CHART_SUMMARY=path, **env)))
        with open(os.path.join(self.run_folder(), "summary.md")) as f:
            return status, f.read(), [r[:2] for r in self.stages()], out


class BothPass(ChartFitPass):
    def test_the_chart_test_runs_once_on_every_song_from_the_runs_build(self):
        status, text, rows, out = self.run_with(PASSED)
        self.assertEqual(status, 0, out)
        self.assertEqual(rows, [[SANITIZED, "passed"], [ORDINARY, "passed"], [SERVER, "passed"]], out)
        calls = [m for m in self.marks_seen() if m.startswith("chart-fit:")]
        self.assertEqual(len(calls), 1, calls)
        self.assertTrue(calls[0].startswith("chart-fit: test-without-building slow=all "), calls[0])
        self.assertIn(f"-only-testing:PraiseLineupTests/ChartFitTests/{TEST}", calls[0])
        self.assertNotIn("-enableThreadSanitizer", calls[0])
        self.assertIn(f"| {SANITIZED} | passed |", text)
        self.assertIn(f"| {ORDINARY} | passed | 1 | 0 | 0 |", text)


class EitherFails(ChartFitPass):
    def test_a_failure_on_every_song_fails_the_run_and_both_are_named(self):
        status, text, rows, out = self.run_with(FAILED, PL_CHART_EXIT="65")
        self.assertEqual(status, 1, out)
        self.assertEqual(rows, [[SANITIZED, "passed"], [ORDINARY, "failed"], [SERVER, "passed"]], out)
        self.assertTrue(text.startswith("Nightly failed"), text)
        self.assertIn(f"| {SANITIZED} | passed |", text)
        self.assertIn(f"| {ORDINARY} | failed |", text)
        self.assertIn(f"- `ChartFitTests/{TEST}()` ({ORDINARY})", text)

    def test_a_skipped_test_is_not_a_pass(self):
        status, text, rows, out = self.run_with(SKIPPED)
        self.assertEqual(status, 1, out)
        self.assertEqual(rows[1], [ORDINARY, "failed"], out)


class TheSanitizedRunFails(ChartFitPass):
    app_files = {"ios/Tools/tsan_unit_tests.sh": SANITIZED_FAILS}

    def test_a_race_fails_the_run_though_every_song_passes_and_both_are_named(self):
        status, text, rows, out = self.run_with(PASSED)
        self.assertEqual(status, 1, out)
        self.assertEqual(rows, [[SANITIZED, "failed"], [ORDINARY, "passed"], [SERVER, "passed"]], out)
        self.assertIn(f"| {SANITIZED} | failed |", text)
        self.assertIn(f"| {ORDINARY} | passed |", text)


class TheBuildFails(ChartFitPass):
    def test_the_pass_that_could_not_run_is_named_as_not_run(self):
        status, text, rows, out = self.run_with(PASSED, PL_BUILD_FAILS="1")
        self.assertEqual(status, 1, out)
        self.assertIn([ORDINARY, "not run"], rows, out)
        self.assertIn(f"| {ORDINARY} | not run |", text)


if __name__ == "__main__":
    unittest.main()
