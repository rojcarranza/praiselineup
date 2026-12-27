#!/usr/bin/env python3
"""Tests ios/Tools/check_ui_times.py, the check that every UI test has a saved time and a slow one a reason (TECH-SPEC section 16).

Intent (issue #1298): the lint fails a UI test over 60 seconds on a device without a reason in the file, and a UI test with no saved
time. Each fault is planted in the working copy's own tests and times, which pass as they are.
Run with: python3 ios/Tools/test_check_ui_times.py
"""

import os
import sys
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import check_ui_times  # noqa: E402
import ui_minutes  # noqa: E402

TEST = "SongTagsUITests/testATagAddedInTheEditorFiltersTheLibrary"


class CheckUITimesTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        """One suite of the working copy with its rows, as reading the whole tree takes over a second for each fault."""
        cls.all_files = ui_minutes.ui_files(ui_minutes.ROOT)
        cls.all_times = ui_minutes.read_times(os.path.join(ui_minutes.ROOT, ui_minutes.TIMES))
        cls.files = {f"ios/PraiseLineupUITests/{name}.swift": cls.all_files[f"ios/PraiseLineupUITests/{name}.swift"] for name in ("UITestCase", "SongTagsUITests")}
        cls.times = {name: row for name, row in cls.all_times.items() if name.startswith("SongTagsUITests/")}

    def findings_with(self, name, iphone, ipad, reason=""):
        return check_ui_times.findings(self.files, {**self.times, name: ({"iphone": iphone, "ipad": ipad}, reason, 7)})

    def test_every_ui_test_of_the_working_copy_passes(self):
        self.assertEqual(check_ui_times.findings(self.all_files, self.all_times), [])

    def test_a_test_over_60_seconds_on_one_device_fails_until_it_has_a_reason(self):
        self.assertEqual(self.findings_with(TEST, 60, 60), [])
        bad = self.findings_with(TEST, 38, 61)
        self.assertEqual(len(bad), 1)
        self.assertTrue(bad[0].startswith(f"ios/Tools/ui_test_times.tsv:7: {TEST} takes 61 s on the iPad, over 60 s, with no reason"), bad[0])
        self.assertEqual(self.findings_with(TEST, 38, 61, "opens the sheet of every tag"), [])

    def test_a_test_with_no_saved_time_fails_where_it_is_written(self):
        times = {name: row for name, row in self.times.items() if name != TEST}
        bad = check_ui_times.findings(self.files, times)
        self.assertEqual(len(bad), 1)
        path, line, rest = bad[0].split(":", 2)
        self.assertIn(f"{TEST} has no saved time", rest)
        self.assertIn("func testATagAddedInTheEditorFiltersTheLibrary(", self.files[path].splitlines()[int(line) - 1])

    def test_a_row_with_no_time_needs_a_reason_and_a_row_whose_test_is_gone_fails(self):
        self.assertIn(f"{TEST} has no time on either device and no reason", "\n".join(self.findings_with(TEST, None, None)))
        self.assertIn("SongTagsUITests/testATagIsRenamed is no UI test", "\n".join(self.findings_with("SongTagsUITests/testATagIsRenamed", 12, 13)))


if __name__ == "__main__":
    unittest.main()
