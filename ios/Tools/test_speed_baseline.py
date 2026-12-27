#!/usr/bin/env python3
"""Tests for how speed_baseline.py saves a baseline from several runs.

Intent (the nightly speed stage passes on the Mac that runs it): the baseline was saved from one quiet run, launch time 4.078 s, and
three trials on a 24 GB Mac under its ordinary load read 5.28, 5.46 and 5.67 s, +46% where +25% is allowed (issue #740). The baseline
is now saved from several runs: each measurement is the median of the runs' medians. The medians below are those three trials' launch
times; the other measurements stand in with one number each.

Intent (PLS-1003): a speed row measured while the Mac was still busy says so first, and the load changes no verdict: on 6 December 2026
the run measured Library's first open on a loaded Mac and failed it, and that night's medians, against the baseline of that night,
still fail the same two measurements with the same words.

Intent (issue #1294): a run of the speed stage limited to some journeys is held to those journeys' measurements alone.
Run with: python3 ios/Tools/test_speed_baseline.py
"""
import json
import os
import sys
import tempfile
import unittest
from unittest import mock

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import speed_baseline

OTHERS = {"Peak memory in stage mode": (69126.688, "kB"), "Stage opening": (1.859, "s"), "Tab switch to Library": (0.085, "s"),
          "Tab switch to Tools": (0.058, "s"), "Tab switch to Lineup": (0.057, "s"),
          "Library first open at 2,000 songs": (0.26, "s"), "Library search per letter at 2,000 songs": (0.07, "s"),
          "Library first open at 5,000 songs": (0.29, "s"), "Library search per letter at 5,000 songs": (0.07, "s"),
          "Add from library first open with the Songbook": (0.16, "s"), "Add from library search per letter with the Songbook": (0.05, "s"),
          "Build a setlist first open with the Songbook": (0.2, "s"), "Song editor key in the chart of a long song": (0.085, "s"),
          "Song editor key in the title of a long song": (0.056, "s")}


def run(launch):
    found = {n: {"median": m, "unit": u} for n, (m, u) in OTHERS.items()}
    found["Launch time"] = {"median": launch, "unit": "s"}
    return found


class SaveFromSeveralRuns(unittest.TestCase):
    def test_the_baseline_is_the_median_of_the_runs(self):
        results = {"a": run(5.283), "b": run(5.46), "c": run(5.674)}
        with tempfile.TemporaryDirectory() as d, mock.patch.object(speed_baseline, "measurements", lambda path: results[path]):
            out = os.path.join(d, "baseline.json")
            speed_baseline.save(["a", "b", "c"], out)
            with open(out) as f:
                saved = json.load(f)
        self.assertEqual(saved["Launch time"], {"median": 5.46, "unit": "s", "allowedSlowdownPercent": 25})
        self.assertEqual(saved["Stage opening"]["median"], 1.859)

    def test_a_measurement_no_run_has_fails_the_save(self):
        without_launch = {k: v for k, v in run(5.0).items() if k != "Launch time"}
        with tempfile.TemporaryDirectory() as d, mock.patch.object(speed_baseline, "measurements", lambda path: without_launch), \
                self.assertRaises(SystemExit):
            speed_baseline.save(["a"], os.path.join(d, "baseline.json"))


# speed_baseline.json as it was on 6 December 2026: each median and allowed slowdown in percent.
BASELINE_OF_THE_NIGHT = {"Launch time": (5.851, "s", 25), "Peak memory in stage mode": (68667.936, "kB", 15), "Stage opening": (1.8526, "s", 30),
                         "Tab switch to Library": (0.0727, "s", 100), "Tab switch to Tools": (0.0583, "s", 100),
                         "Tab switch to Lineup": (0.0566, "s", 100), "Library first open at 2,000 songs": (0.2631, "s", 100),
                         "Library search per letter at 2,000 songs": (0.074, "s", 100), "Library first open at 5,000 songs": (0.2945, "s", 100),
                         "Library search per letter at 5,000 songs": (0.0719, "s", 100)}
# The medians that night's speed.xcresult and speed-tabs.xcresult hold, read with speed_baseline.measurements.
MEDIANS_OF_THE_NIGHT = {"Launch time": 3.983985, "Peak memory in stage mode": 70617.656, "Stage opening": 1.833715,
                        "Tab switch to Library": 0.115493, "Tab switch to Tools": 0.115392, "Tab switch to Lineup": 0.099337,
                        "Library first open at 2,000 songs": 0.586826, "Library search per letter at 2,000 songs": 0.091253,
                        "Library first open at 5,000 songs": 0.641397, "Library search per letter at 5,000 songs": 0.10089}
# The detail of the speed row that night printed, in stages.tsv.
ROW_OF_THE_NIGHT = ("ok: Launch time 3.984 s against 5.851 (-32%, allowed +25%) | ok: Peak memory in stage mode 70617.656 kB against 68667.936 "
                    "(+3%, allowed +15%) | ok: Stage opening 1.834 s against 1.853 (-1%, allowed +30%) | ok: Tab switch to Library 0.115 s "
                    "against 0.073 (+59%, allowed +100%, at most 0.25 s) | ok: Tab switch to Tools 0.115 s against 0.058 (+98%, allowed +100%, "
                    "at most 0.25 s) | ok: Tab switch to Lineup 0.099 s against 0.057 (+76%, allowed +100%, at most 0.25 s) | slower: Library "
                    "first open at 2,000 songs 0.587 s against 0.263 (+123%, allowed +100%, at most 0.5 s) | ok: Library search per letter at "
                    "2,000 songs 0.091 s against 0.074 (+23%, allowed +100%, at most 0.15 s) | slower: Library first open at 5,000 songs 0.641 s "
                    "against 0.294 (+118%, allowed +100%, at most 0.5 s) | ok: Library search per letter at 5,000 songs 0.101 s against 0.072 "
                    "(+40%, allowed +100%, at most 0.15 s)")


class CheckOnABusyMac(unittest.TestCase):
    def check(self, busy):
        units = {n: u for n, (_, u, _) in BASELINE_OF_THE_NIGHT.items()}
        found = {n: {"median": m, "unit": units[n], "runs": 5} for n, m in MEDIANS_OF_THE_NIGHT.items()}
        # That night's run tracked ten measurements; the sheets' three came later (PLS-1116).
        with tempfile.TemporaryDirectory() as d, mock.patch.object(speed_baseline, "measurements", lambda paths: found), \
                mock.patch.object(speed_baseline, "TRACKED", speed_baseline.TRACKED[:10]):
            baseline = os.path.join(d, "speed_baseline.json")
            with open(baseline, "w") as f:
                json.dump({n: {"median": m, "unit": u, "allowedSlowdownPercent": pct} for n, (m, u, pct) in BASELINE_OF_THE_NIGHT.items()}, f)
            return speed_baseline.check("speed.xcresult,speed-tabs.xcresult", baseline, "0", busy)

    def test_the_row_opens_with_why_the_mac_was_busy_and_keeps_its_verdict(self):
        busy = "speed-tabs: the Mac was still busy after 900 s: CPU 2% idle, under 50%"
        row = self.check(busy)
        self.assertEqual(row[1:5], ["failed", 8, 2, 0])
        self.assertEqual(row[5], f"measured while the Mac was busy ({busy}) | {ROW_OF_THE_NIGHT}")

    def test_a_row_measured_on_a_quiet_mac_is_the_nights_row(self):
        self.assertEqual(self.check("")[5], ROW_OF_THE_NIGHT)


class SheetsWithTheSongbook(unittest.TestCase):
    """Intent (PLS-1116): Add from library took 4.9 s to open and 3.7 s a letter with the Songbook on, and the nightly run held no sheet to a
    speed. Each sheet is held to 0.5 s to open and 0.15 s a letter, however slow its saved baseline reads."""
    NAMES = ["Add from library first open with the Songbook", "Add from library search per letter with the Songbook",
             "Build a setlist first open with the Songbook"]

    def row(self, medians):
        baseline = {n: {"median": 0.01, "unit": "s", "allowedSlowdownPercent": 100000} for _, _, n, _, _ in speed_baseline.TRACKED}
        found = {n: {"median": 0.01, "unit": "s", "runs": 5} for n in baseline}
        found.update({n: {"median": m, "unit": "s", "runs": 5} for n, m in medians.items()})
        with tempfile.TemporaryDirectory() as d, mock.patch.object(speed_baseline, "measurements", lambda paths: found):
            path = os.path.join(d, "speed_baseline.json")
            with open(path, "w") as f:
                json.dump(baseline, f)
            return speed_baseline.check("speed.xcresult", path, "0")

    def test_the_eager_list_of_the_captains_bug_fails_all_three(self):
        row = self.row({self.NAMES[0]: 4.9, self.NAMES[1]: 3.7, self.NAMES[2]: 4.0})
        self.assertEqual(row[1], "failed")
        for name in self.NAMES:
            self.assertIn(f"slower: {name}", row[5])

    def test_the_lazy_list_of_the_lab_passes(self):
        row = self.row({self.NAMES[0]: 0.16, self.NAMES[1]: 0.09, self.NAMES[2]: 0.2})
        self.assertEqual(row[1:5], ["passed", len(speed_baseline.TRACKED), 0, 0])


class EditorKeysOnALongSong(unittest.TestCase):
    """Intent (issue #1209): each key typed into the song editor on a long song is taken well under the time between keys. On Soldiers of
    Christ, Arise in a Release build a key read 0.260 s in the chart and 0.218 s in the title while each key rebuilt the whole editor, and
    0.085 s and 0.056 s once it drew only what the key changed (the medians of five rounds). PLS-1183's goal is well under 0.1 s a key with the
    chart in a box of its own, so each is held to 0.1 s however slow its saved baseline reads; the chart field as tall as the song read 0.141 s
    and the title 0.105 s at worst."""
    NAMES = ["Song editor key in the chart of a long song", "Song editor key in the title of a long song"]
    row = SheetsWithTheSongbook.row

    def test_the_keys_that_rebuilt_the_whole_editor_fail_both(self):
        row = self.row({self.NAMES[0]: 0.260091, self.NAMES[1]: 0.21755})
        self.assertEqual(row[1], "failed")
        for name in self.NAMES:
            self.assertIn(f"slower: {name}", row[5])

    def test_the_slowest_keys_of_the_full_height_chart_fail_both(self):
        row = self.row({self.NAMES[0]: 0.141, self.NAMES[1]: 0.105})
        self.assertEqual(row[1], "failed")
        for name in self.NAMES:
            self.assertIn(f"slower: {name}", row[5])

    def test_the_keys_that_draw_only_what_they_change_pass(self):
        row = self.row({self.NAMES[0]: 0.084797, self.NAMES[1]: 0.05615})
        self.assertEqual(row[1:5], ["passed", len(speed_baseline.TRACKED), 0, 0])


class OnlySomeJourneys(unittest.TestCase):
    """The medians are a real run's, 26 December 2026, held to the baseline saved before it."""
    CHART, TITLE = "testSongEditorChartTyping", "testSongEditorTitleTyping"
    CHART_KEY, TITLE_KEY = EditorKeysOnALongSong.NAMES
    SAVED = {CHART_KEY: 0.0572, TITLE_KEY: 0.0477, "Launch time": 5.851}

    def check(self, medians, *journeys):
        found = {n: {"median": m, "unit": "s", "runs": 5} for n, m in medians.items()}
        with tempfile.TemporaryDirectory() as d, mock.patch.object(speed_baseline, "measurements", lambda paths: found):
            path = os.path.join(d, "speed_baseline.json")
            with open(path, "w") as f:
                json.dump({n: {"median": m, "unit": "s", "allowedSlowdownPercent": 100} for n, m in self.SAVED.items()}, f)
            return speed_baseline.check("speed-tabs.xcresult", path, "0", journeys=journeys)

    def test_measurements_of_the_other_journeys_are_not_missed(self):
        row = self.check({self.CHART_KEY: 0.0654, self.TITLE_KEY: 0.057}, self.CHART, self.TITLE)
        self.assertEqual(row, [f"Speed: only {self.CHART}, {self.TITLE}", "passed", 2, 0, 0,
                               "ok: Song editor key in the chart of a long song 0.065 s against 0.057 (+14%, allowed +100%, at most 0.1 s) | "
                               "ok: Song editor key in the title of a long song 0.057 s against 0.048 (+19%, allowed +100%, at most 0.1 s)"])

    def test_a_listed_journey_that_measured_nothing_fails(self):
        row = self.check({self.CHART_KEY: 0.0654}, self.CHART, self.TITLE)
        self.assertEqual(row[1:5], ["failed", 1, 1, 0])
        self.assertIn(f"{self.TITLE_KEY}: not measured", row[5])

    def test_a_listed_journey_that_got_slower_fails(self):
        row = self.check({self.TITLE_KEY: 0.21755}, self.TITLE)
        self.assertEqual(row[1:5], ["failed", 0, 1, 0])
        self.assertIn(f"slower: {self.TITLE_KEY}", row[5])

    def test_a_listed_journey_no_measurement_is_held_for_fails(self):
        row = self.check({self.TITLE_KEY: 0.057}, self.TITLE, "testSetlistTyping")
        self.assertEqual(row[1:5], ["failed", 1, 1, 0])
        self.assertIn("testSetlistTyping: no measurement is held for it", row[5])


if __name__ == "__main__":
    unittest.main()
