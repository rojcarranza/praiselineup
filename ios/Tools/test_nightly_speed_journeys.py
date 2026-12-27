#!/usr/bin/env python3
"""Tests for the full run's --speed-journeys list, which limits the speed stage to some of its journeys.

Intent (issue #1294): a change to one screen measures only that screen's speed journeys, on the same build, simulator and settling wait as
in the full run, so the values stay comparable with the saved ones; with no list the stage runs all ten, as before. One change to the
song editor had run the whole stage three times, 69 minutes, for two journeys of 35 and 212 s.

The real nightly_ui_tests.sh, speed_baseline.py, settle_simulator.py and mac_quiet.py run here against stand-ins of Xcode's tools; the
readings are those of a full run that passed on 26 December 2026.
Run with: python3 ios/Tools/test_nightly_speed_journeys.py
"""
import json
import os
import subprocess
import sys
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import test_nightly_stop as stop

DEBUG, SPEED = "PraiseLineup Debug", "PraiseLineupSpeed Speed"
# Each journey of the class with its [metric, unit, readings], as the run's result bundles hold them.
JOURNEYS = {
    "testLaunchTime": [
        ["ApplicationLaunch-ApplicationFirstFramePresentationResponsive.duration", "s", [2.6355, 2.6826, 2.7099, 2.6611, 2.6859]]],
    "testStageModeMemory": [
        ["Memory-com.rojcarranza.praiselineup.physical_peak", "kB", [75647.52, 75794.952, 75926.048, 75778.592, 75663.904]]],
    "testStageOpening": [
        ["Clock.time.monotonic", "s", [1.8838, 1.8717, 1.8817, 1.9096, 1.8743]]],
    "testTabSwitches": [
        ["OSSignpost-ToLibrary.duration", "s", [0.0401, 0.0401, 0.0373, 0.0396, 0.0362]],
        ["OSSignpost-ToTools.duration", "s", [0.0412, 0.0555, 0.0408, 0.0549, 0.0392]],
        ["OSSignpost-ToLineup.duration", "s", [0.0389, 0.0392, 0.0382, 0.0379, 0.0545]]],
    "testLibraryAt2000Songs": [
        ["OSSignpost-Search.duration", "s", [0.1188, 0.1262, 0.1279, 0.1248, 0.1263]],
        ["OSSignpost-ToLibrary.duration", "s", [0.1768, 0.1926, 0.1928, 0.1933, 0.1936]]],
    "testLibraryAt5000Songs": [
        ["OSSignpost-Search.duration", "s", [0.1214, 0.1264, 0.1275, 0.1128, 0.1182]],
        ["OSSignpost-ToLibrary.duration", "s", [0.193, 0.1763, 0.1933, 0.1768, 0.1926]]],
    "testAddFromLibrary": [
        ["OSSignpost-AddSearch.duration", "s", [0.0431, 0.0599, 0.0435, 0.0435, 0.0464]],
        ["OSSignpost-AddFromLibraryOpen.duration", "s", [0.1992, 0.1992, 0.1986, 0.1993, 0.1993]]],
    "testBuildASetlist": [
        ["OSSignpost-SetlistOpen.duration", "s", [0.2343, 0.2333, 0.2335, 0.2493, 0.2344]]],
    "testSongEditorChartTyping": [
        ["OSSignpost-EditorChartKey.duration", "s", [0.0687, 0.0654, 0.0675, 0.0634, 0.0572]]],
    "testSongEditorTitleTyping": [
        ["OSSignpost-EditorFieldKey.duration", "s", [0.0614, 0.0461, 0.058, 0.0498, 0.057]]],
}
# speed_baseline.json as it was that day: each median and allowed slowdown in percent.
SAVED = {
    "Launch time": (5.851, "s", 25),
    "Peak memory in stage mode": (68667.936, "kB", 15),
    "Stage opening": (1.8526, "s", 30),
    "Tab switch to Library": (0.0727, "s", 100),
    "Tab switch to Tools": (0.0583, "s", 100),
    "Tab switch to Lineup": (0.0566, "s", 100),
    "Library first open at 2,000 songs": (0.2631, "s", 100),
    "Library search per letter at 2,000 songs": (0.074, "s", 100),
    "Library first open at 5,000 songs": (0.2945, "s", 100),
    "Library search per letter at 5,000 songs": (0.0719, "s", 100),
    "Add from library first open with the Songbook": (0.2477, "s", 100),
    "Add from library search per letter with the Songbook": (0.0612, "s", 100),
    "Build a setlist first open with the Songbook": (0.2009, "s", 100),
    "Song editor key in the chart of a long song": (0.0572, "s", 100),
    "Song editor key in the title of a long song": (0.0477, "s", 100),
}
EDITOR = ["testSongEditorChartTyping", "testSongEditorTitleTyping"]

# Notes each build and each test run with its scheme, configuration and journeys, and puts the readings of the journeys it was asked for
# into the result bundle, chosen as xcodebuild chooses them: -only-testing a class or a test, less each -skip-testing.
XCODEBUILD = """#!/usr/bin/env python3
import json, os, sys
args = sys.argv[1:]
after = lambda name, default="": args[args.index(name) + 1] if name in args else default
build = after("-scheme") + " " + after("-configuration", "Debug")
if "build-for-testing" in args:
    seen = {"built": build}
else:
    with open(os.environ["PL_JOURNEYS"]) as f:
        journeys = json.load(f)
    suite = "PraiseLineupUITests/PerformanceUITests"
    only = [a.split(":", 1)[1] for a in args if a.startswith("-only-testing:")]
    skip = [a.split(":", 1)[1] for a in args if a.startswith("-skip-testing:")]
    ran = [j for j in journeys if (suite in only or f"{suite}/{j}" in only) and f"{suite}/{j}" not in skip]
    seen = {"measured": ran, "on": build}
    os.makedirs(after("-resultBundlePath"))
    with open(os.path.join(after("-resultBundlePath"), "metrics.json"), "w") as f:
        json.dump([{"testIdentifier": f"PerformanceUITests/{j}()", "testRuns": [{"metrics": [
            {"identifier": "com.apple.dt.XCTMetric_" + m, "unitOfMeasurement": u, "measurements": r} for m, u, r in journeys[j]]}]}
            for j in ran], f)
with open(os.environ["PL_MARKS"], "a") as f:
    f.write(json.dumps(seen) + "\\n")
print("** TEST BUILD SUCCEEDED **" if "built" in seen else "** TEST EXECUTE SUCCEEDED **")
"""
# simctl is test_nightly_stop's; xcresulttool reads what the xcodebuild stand-in wrote into the bundle.
XCRUN = """#!/bin/sh
if [ "$1" = xcresulttool ]; then
  prev=""
  for a; do [ "$prev" = --path ] && { cat "$a/metrics.json" 2> /dev/null; exit; }; prev=$a; done
fi
exec "$(dirname "$0")/xcrun-devices" "$@"
"""


with open(os.path.join(stop.TOOLS, "speed_baseline.py")) as source:
    SPEED_SCRIPT = source.read()


class SpeedJourneys(stop.ScratchCheckouts):
    xcodebuild = XCODEBUILD
    xcrun = XCRUN
    app_files = {"ios/Tools/speed_baseline.py": SPEED_SCRIPT, "ios/Tools/speed_baseline.json": json.dumps(
        {n: {"median": m, "unit": u, "allowedSlowdownPercent": pct} for n, (m, u, pct) in SAVED.items()})}

    def script(self, *args):
        readings = os.path.join(self.tmp.name, "journeys.json")
        with open(readings, "w") as f:
            json.dump(JOURNEYS, f)
        done = subprocess.run(["/bin/sh", os.path.join(self.app, "ios/Tools/nightly_ui_tests.sh"), *args, "--no-post"],
                              env=dict(self.env, PL_JOURNEYS=readings), capture_output=True, text=True, timeout=180)
        return done.returncode, done.stdout + done.stderr

    def xcodebuild_runs(self):
        return [json.loads(m) for m in self.marks_seen() if m.startswith("{")]

    def waits(self):
        """The clones that settled and then waited for a quiet Mac."""
        logs = os.listdir(self.run_folder())
        return sorted(n[:-len("-settle.log")] for n in logs if n.endswith("-settle.log") and n.replace("-settle", "-quiet") in logs)

    def test_a_list_measures_only_its_journeys_on_the_build_they_are_saved_from(self):
        status, out = self.script("--ref", "origin/main", "--speed-journeys", ",".join(EDITOR))
        self.assertEqual(self.xcodebuild_runs(), [{"built": SPEED}, {"measured": EDITOR, "on": SPEED}], out)
        self.assertEqual(self.waits(), ["speed-tabs"])
        [row] = self.stages()
        self.assertEqual(row[:5], ["Speed: only testSongEditorChartTyping, testSongEditorTitleTyping", "passed", "2", "0", "0"], row)
        self.assertEqual(status, 0, out)

    def test_a_journey_saved_from_the_debug_build_needs_no_speed_build(self):
        status, out = self.script("--ref", "origin/main", "--speed-journeys", "testStageOpening")
        self.assertEqual(self.xcodebuild_runs(), [{"built": DEBUG}, {"measured": ["testStageOpening"], "on": DEBUG}], out)
        self.assertEqual(self.waits(), ["speed"])
        self.assertEqual([r[:5] for r in self.stages()], [["Speed: only testStageOpening", "passed", "1", "0", "0"]])
        self.assertEqual(status, 0, out)

    def test_no_list_measures_all_ten_each_on_its_own_build(self):
        status, out = self.script("--ref", "origin/main", "--only", "speed")
        self.assertEqual(self.xcodebuild_runs(), [
            {"built": DEBUG}, {"measured": ["testLaunchTime", "testStageModeMemory", "testStageOpening"], "on": DEBUG},
            {"built": SPEED}, {"measured": ["testTabSwitches", "testLibraryAt2000Songs", "testLibraryAt5000Songs", "testAddFromLibrary",
                                            "testBuildASetlist", *EDITOR], "on": SPEED}], out)
        self.assertEqual(self.waits(), ["speed", "speed-tabs"])
        self.assertEqual([r[1:5] for r in self.stages()], [["passed", "15", "0", "0"]])
        self.assertEqual(status, 0, out)

    def test_a_list_that_cannot_be_measured_is_refused_before_a_run_starts(self):
        for args, reason in ((["testSongEditorTitle"], "no speed journey is called testSongEditorTitle;"), (["testStageOpening,testLanchTime"], "called testLanchTime;"),
                             ([""], "usage:"), ([","], "usage:"), (["testStageOpening", "--save-speed-baseline"], "usage:")):
            status, out = self.script("--ref", "origin/main", "--speed-journeys", *args)
            self.assertEqual(status, 2, (args, out))
            self.assertIn(reason, out)
        self.assertFalse(os.path.exists(os.path.join(self.home, "runs")))


if __name__ == "__main__":
    unittest.main()
