#!/usr/bin/env python3
"""Tests for two stages of the full run that are one command each: the release archive (PLS-813, part 3) and the random orders.

Intent (PLS-813's approved plan, part 3: "build the release version in every run"): 0.2.1 and 0.2.2 reached TestFlight without the Google,
Spotify and TelemetryDeck ids, found only after upload. So each full run builds the unsigned Release archive and fails its own row, with the
checker's words, when the archive lacks one of them; a passing row leaves no archive or derived data behind (they are gigabytes).

The random orders (issue #1510): before each TestFlight upload, at least 20,000 orders of a seed no run had before are played, and an order
that breaks a fact fails the run, with the order in the row's words.

check_archive.py is a stand-in here, as xcodebuild is in test_nightly_stop.py: the real checker is tested in test_check_archive.py, and
this file tests only how the run records its answer. Its lines are the shape the real one prints (`problem: ...`). So is random-orders.sh, which test_random_orders.py checks.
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


class RandomOrders(ScratchCheckouts):
    only = "orders"

    def test_the_run_plays_twenty_thousand_orders_of_a_new_seed(self):
        status, out = self.finish(self.start(self.env))
        self.assertEqual((status, [r[:2] for r in self.stages()]), (0, [["Random orders", "passed"]]), out)
        self.assertEqual([m for m in self.marks_seen() if m.startswith("random orders")], ["random orders new 20000"])


class RandomOrdersFail(ScratchCheckouts):
    only = "orders"
    broken = "phone B shows the posts of Hope as post | ben10, the server holds nothing more: B offline ; B switches ; B writes post"
    app_files = {"proofs/cases/app/random-orders.sh": f"#!/bin/sh\necho 'problem: {broken} (order 41 of seed 1798662000)'\nexit 1\n"}

    def test_the_failing_order_is_the_rows_words(self):
        status, out = self.finish(self.start(self.env))
        self.assertEqual(status, 1, out)
        self.assertEqual(self.stages()[0][:2], ["Random orders", "failed"])
        self.assertEqual(self.stages()[0][5].strip(), self.broken + " (order 41 of seed 1798662000)")


if __name__ == "__main__":
    unittest.main()
