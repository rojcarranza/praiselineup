#!/usr/bin/env python3
"""Tests ios/Tools/known_findings.py, which check_doc_facts.py, check_folder_order.py, check_settings_reads.py and check_test_actors.py filter
their findings through.

Intent (the owner's ask to remove the baseline tool while the project's other checks keep working): a finding that was there when a check
was added stays quiet, and one more in the same file, or one in an unlisted file, fails. Run with: python3 ios/Tools/test_known_findings.py
"""

import os
import shutil
import sys
import tempfile
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from known_findings import LIST, new_findings  # noqa: E402

# Lines check_folder_order.py printed for the project.
ACCOUNT = "ios/PraiseLineup/Account/AccountModel.swift"
TWO = [ACCOUNT + ":13: Account uses Store from Store, which is above it (docs/ARCHITECTURE.md, Folder order)",
       ACCOUNT + ":407: Account uses ChangesDTO from Sync, which is above it (docs/ARCHITECTURE.md, Folder order)"]


class KnownFindings(unittest.TestCase):
    def setUp(self):
        self.root = tempfile.mkdtemp()
        self.addCleanup(shutil.rmtree, self.root, True)
        os.makedirs(os.path.join(self.root, os.path.dirname(LIST)))
        with open(os.path.join(self.root, LIST), "w", encoding="utf-8") as fh:
            fh.write(f"# check, path, count\nfolder-order\t{ACCOUNT}\t2\n")

    def test_the_listed_count_is_quiet_and_so_is_one_fewer(self):
        self.assertEqual(new_findings(self.root, "folder-order", TWO), [])
        self.assertEqual(new_findings(self.root, "folder-order", TWO[:1]), [])

    def test_one_more_than_listed_shows_every_finding_of_the_file(self):
        three = TWO + [ACCOUNT + ":413: Account uses DateDTO from Sync, which is above it (docs/ARCHITECTURE.md, Folder order)"]
        self.assertEqual(new_findings(self.root, "folder-order", three), three)

    def test_an_entry_of_another_check_allows_nothing(self):
        self.assertEqual(new_findings(self.root, "doc-facts", TWO), TWO)


if __name__ == "__main__":
    unittest.main()
