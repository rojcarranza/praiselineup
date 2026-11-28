#!/usr/bin/env python3
"""Tests for the release archive stage of the full run (PLS-813, part 3).

Intent (PLS-813's approved plan, part 3: "build the release version in every run"): 0.2.1 and 0.2.2 reached TestFlight without the Google,
Spotify and TelemetryDeck ids, found only after upload. So each full run builds the unsigned Release archive and fails its own row, with the
checker's words, when the archive lacks one of them; a passing row leaves no archive or derived data behind (they are gigabytes).

check_archive.py is a stand-in here, as xcodebuild is in test_nightly_stop.py: the real checker is tested in test_check_archive.py, and
this file tests only how the run records its answer. Its lines are the shape the real one prints (`problem: ...`).
Run with: python3 ios/Tools/test_nightly_archive.py
"""

import os
import unittest

from test_nightly_stop import ScratchCheckouts

GOOD_CHECKER = """import os, sys
# check_archive.py build <source> <archive> <derived data>
os.makedirs(sys.argv[3] + "/Build"); os.makedirs(sys.argv[4] + "/Build")
open(os.environ["PL_MARKS"], "a").write("archived " + sys.argv[3] + "\\n")
"""
BAD_CHECKER = """import os, sys
os.makedirs(sys.argv[3] + "/Build"); os.makedirs(sys.argv[4] + "/Build")
print("problem: the app's PLGoogleClientID is empty, so it would ship without Sign in with Google")
print("problem: Payments.releaseEnabled is true; it must be false in a build for the store")
sys.exit(1)
"""
ROW = "Release archive, unsigned"


class ArchiveStage(ScratchCheckouts):
    only = "archive"
    checker = GOOD_CHECKER

    def setUp(self):
        self.app_files = {"ios/Tools/check_archive.py": self.checker}
        super().setUp()

    def run_stage(self):
        status, out = self.finish(self.start(self.env))
        return status, out, self.stages()


class ArchivePasses(ArchiveStage):
    def test_a_good_archive_is_a_passed_row_and_leaves_nothing_behind(self):
        status, out, rows = self.run_stage()
        self.assertEqual((status, [r[:2] for r in rows]), (0, [[ROW, "passed"]]), out)
        self.assertEqual([n for n in os.listdir(self.run_folder()) if "Archive" in n or n.endswith(".xcarchive")], [])


class ArchiveFails(ArchiveStage):
    checker = BAD_CHECKER

    def test_the_checkers_problems_are_the_rows_words(self):
        status, out, rows = self.run_stage()
        self.assertEqual(status, 1, out)
        self.assertEqual(rows[0][:2], [ROW, "failed"])
        self.assertEqual(rows[0][5].strip(), "the app's PLGoogleClientID is empty, so it would ship without Sign in with Google"
                         " | Payments.releaseEnabled is true; it must be false in a build for the store")

    def test_a_failed_archive_names_itself_in_failures_tsv_so_a_fix_task_is_filed(self):
        self.run_stage()
        with open(os.path.join(self.run_folder(), "failures.tsv")) as f:
            self.assertEqual(f.read().split("\t")[:2], [ROW, "-"])


if __name__ == "__main__":
    unittest.main()
