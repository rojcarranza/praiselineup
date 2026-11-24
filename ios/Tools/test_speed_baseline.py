#!/usr/bin/env python3
"""Tests for how speed_baseline.py saves a baseline from several runs.

Intent (the nightly speed stage passes on the Mac that runs it): the baseline was saved from one quiet run, launch time 4.078 s, and
three trials on a 24 GB Mac under its ordinary load read 5.28, 5.46 and 5.67 s, +46% where +25% is allowed (issue #740). The baseline
is now saved from several runs: each measurement is the median of the runs' medians. The medians below are those three trials' launch
times; the other measurements stand in with one number each.
Run with: python3 ios/Tools/test_speed_baseline.py
"""
import json
import os
import sys
import tempfile
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import speed_baseline

OTHERS = {"Peak memory in stage mode": (69126.688, "kB"), "Stage opening": (1.859, "s"), "Tab switch to Library": (0.085, "s"),
          "Tab switch to Tools": (0.058, "s"), "Tab switch to Lineup": (0.057, "s"),
          "Library first open at 2,000 songs": (0.26, "s"), "Library search per letter at 2,000 songs": (0.07, "s"),
          "Library first open at 5,000 songs": (0.29, "s"), "Library search per letter at 5,000 songs": (0.07, "s")}


def run(launch):
    found = {n: {"median": m, "unit": u} for n, (m, u) in OTHERS.items()}
    found["Launch time"] = {"median": launch, "unit": "s"}
    return found


class SaveFromSeveralRuns(unittest.TestCase):
    def test_the_baseline_is_the_median_of_the_runs(self):
        results = {"a": run(5.283), "b": run(5.46), "c": run(5.674)}
        speed_baseline.measurements = lambda path: results[path]
        with tempfile.TemporaryDirectory() as d:
            out = os.path.join(d, "baseline.json")
            speed_baseline.save(["a", "b", "c"], out)
            saved = json.load(open(out))
        self.assertEqual(saved["Launch time"], {"median": 5.46, "unit": "s", "allowedSlowdownPercent": 25})
        self.assertEqual(saved["Stage opening"]["median"], 1.859)

    def test_a_measurement_no_run_has_fails_the_save(self):
        speed_baseline.measurements = lambda path: {k: v for k, v in run(5.0).items() if k != "Launch time"}
        with tempfile.TemporaryDirectory() as d, self.assertRaises(SystemExit):
            speed_baseline.save(["a"], os.path.join(d, "baseline.json"))


if __name__ == "__main__":
    unittest.main()
