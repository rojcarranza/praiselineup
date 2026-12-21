#!/usr/bin/env python3
"""Tests ios/Tools/check_folder_order.py, the lint step behind the folder order (docs/ARCHITECTURE.md, "Folder order"; item 5 of PLS-1091).

Intent: a new reference from a folder to a folder above it fails the lint; a reference downward, a name in a comment or a string, a private
name and a name two folders declare pass; ChordKit, ChordDiagrams, PracticeAudio and Domain, the bottom of the order, reference nothing above
them; the document lists the folders in the order the script checks. Run with: python3 ios/Tools/test_check_folder_order.py
"""

import contextlib
import io
import os
import sys
import tempfile
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import check_folder_order as order  # noqa: E402

SONG = "struct Song { var title: String }\n"
SCREEN = "struct SongScreen { let song: Song }\n"
PLANTED = "import Foundation\n\nstruct Practice {\n    let screen: SongScreen\n}\n"


def tree(files):
    """A temporary working copy holding the given Swift files, by path under the app folder."""
    root = tempfile.mkdtemp()
    for path, text in files.items():
        full = os.path.join(root, order.APP, path)
        os.makedirs(os.path.dirname(full), exist_ok=True)
        with open(full, "w", encoding="utf-8") as fh:
            fh.write(text)
    return root


def run(root, args=()):
    out = io.StringIO()
    with contextlib.redirect_stdout(out):
        status = order.main(root, args)
    return status, out.getvalue()


class FolderOrderTests(unittest.TestCase):
    def test_a_reference_up_the_order_fails_and_names_file_line_and_folders(self):
        status, out = run(tree({"Domain/Song.swift": SONG, "Screens/SongScreen.swift": SCREEN, "Domain/Practice.swift": PLANTED}))
        self.assertEqual(status, 1)
        self.assertIn("ios/PraiseLineup/Domain/Practice.swift:4: Domain uses SongScreen from Screens, which is above it", out)

    def test_a_reference_down_the_order_passes(self):
        status, out = run(tree({"Domain/Song.swift": SONG, "Screens/SongScreen.swift": SCREEN}))
        self.assertEqual((status, out), (0, "\n"))

    def test_a_name_in_a_comment_or_a_string_is_no_reference(self):
        text = 'let note = "SongScreen draws it"\n// SongScreen draws it\n/* SongScreen\n   draws it */\nstruct Practice {}\n'
        status, _ = run(tree({"Screens/SongScreen.swift": SCREEN, "Domain/Practice.swift": text}))
        self.assertEqual(status, 0)

    def test_a_private_declaration_is_no_target(self):
        status, _ = run(tree({"Screens/Hidden.swift": "private struct SongScreen {}\n", "Domain/Practice.swift": PLANTED}))
        self.assertEqual(status, 0)

    def test_a_name_declared_in_two_folders_is_skipped(self):
        status, _ = run(tree({"Screens/A.swift": SCREEN, "App/B.swift": SCREEN, "Domain/Practice.swift": PLANTED}))
        self.assertEqual(status, 0)

    def test_a_folder_outside_the_order_fails(self):
        status, out = run(tree({"Widgets/Tile.swift": "struct Tile {}\n"}))
        self.assertEqual(status, 1)
        self.assertIn("folder Widgets is not in the folder order", out)

    def test_the_report_counts_each_pair_of_folders(self):
        _, out = run(tree({"Screens/SongScreen.swift": SCREEN, "Domain/Practice.swift": PLANTED}), ["--report"])
        self.assertIn("1  Domain -> Screens", out)
        self.assertIn("1  upward references in 1 pairs of folders", out)

    def test_the_bottom_of_the_order_reaches_nothing_above_it(self):
        bottom = {"ChordKit", "ChordDiagrams", "PracticeAudio", "Domain"}
        self.assertEqual(order.ORDER[:4], ["ChordKit", "ChordDiagrams", "PracticeAudio", "Domain"])
        bad = [line for line in order.findings(order.read_app(order.ROOT)) if line.split("/")[2] in bottom]
        self.assertEqual(bad, [])

    def test_every_folder_of_the_app_is_in_the_order(self):
        self.assertEqual([line for line in order.findings(order.read_app(order.ROOT)) if "is not in the folder order" in line], [])

    def test_the_document_lists_the_folders_in_the_order_the_script_checks(self):
        with open(os.path.join(order.ROOT, "docs/ARCHITECTURE.md"), encoding="utf-8") as fh:
            section = fh.read().split("## Folder order", 1)[1].split("\n## ", 1)[0]
        listed = [section.index(f"`{name}/`") for name in order.ORDER]
        self.assertEqual(listed, sorted(listed))


if __name__ == "__main__":
    unittest.main()
