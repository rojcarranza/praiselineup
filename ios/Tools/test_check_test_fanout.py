#!/usr/bin/env python3
"""Tests ios/Tools/check_test_fanout.py, the check that keeps a unit test from taking every core of the Mac.

Intent (issue #1263): the past-date reading test and the Script note test failed now and then under load and passed alone, most likely
while the chart fit test held every core. That test's old line fails the check wherever a unit test lives; the helper that replaced it passes.
Run with: python3 ios/Tools/test_check_test_fanout.py
"""

import contextlib
import io
import os
import sys
import tempfile
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import check_test_fanout as fanout  # noqa: E402

# The line the chart fit test held in the commit whose UI run failed (552eb084).
OLD_LINE = "                DispatchQueue.concurrentPerform(iterations: songs.count) { index in\n"
TODAYS_LINE = "                BoundedParallel.perform(iterations: songs.count) { index in\n"


def run(files):
    """The command's exit code and words on a repository that holds only these files."""
    with tempfile.TemporaryDirectory() as repo:
        for path, text in files.items():
            os.makedirs(os.path.dirname(os.path.join(repo, path)), exist_ok=True)
            with open(os.path.join(repo, path), "w", encoding="utf-8") as fh:
                fh.write(text)
        out = io.StringIO()
        with contextlib.redirect_stdout(out):
            code = fanout.main(repo)
    return code, out.getvalue()


class CheckTestFanoutTests(unittest.TestCase):
    def test_the_chart_fit_tests_old_line_fails_in_the_apps_tests_and_in_a_packages(self):
        for path in ["ios/PraiseLineupTests/Screens/ChartFitTests.swift", "ios/Packages/ChordKit/Tests/ChordKitTests/ParseTests.swift"]:
            with self.subTest(path=path):
                code, words = run({path: "// fits every song\n" + OLD_LINE})
                self.assertEqual(code, 1)
                self.assertTrue(words.startswith(f"{path}:2: "), words)

    def test_the_bounded_helper_passes_and_so_do_comments_and_the_apps_own_import(self):
        code, words = run({
            "ios/PraiseLineupTests/Screens/ChartFitTests.swift": TODAYS_LINE,
            "ios/PraiseLineupTests/Support/BoundedParallel.swift": "/// `DispatchQueue.concurrentPerform` starts one worker per core\n",
            "ios/PraiseLineup/Import/SongImport.swift": "DispatchQueue.concurrentPerform(iterations: readers) { _ in }\n"})
        self.assertEqual((code, words.strip()), (0, ""))


if __name__ == "__main__":
    unittest.main()
