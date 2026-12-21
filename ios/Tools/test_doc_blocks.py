#!/usr/bin/env python3
"""Tests ios/Tools/doc_blocks.py, which writes the lists the code owns into the documents and fails when a block differs (PLS-1234, area 6).

Intent: each kind of block (extra-tests, lint-steps, launch-arguments, ui-suites) holds exactly what the tree says; a block edited by hand
or left behind by a change to the tree fails the lint with its line; --write repairs it and a second run passes; an unknown block name and
an unpaired marker fail; text outside a block is never touched. Run with: python3 ios/Tools/test_doc_blocks.py
"""

import contextlib
import io
import json
import os
import subprocess
import sys
import tempfile
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import doc_blocks as blocks  # noqa: E402

PROFILE = {"extra_tests": ["python3 a/test_one.py", "python3 b/test_two.py"], "lint_steps": {"biome": "npx biome lint x.js", "scan": "python3 scan.py"}}
SOURCES = {
    ".baseline/profile.json": json.dumps(PROFILE),
    "ios/PraiseLineup/App/LaunchState.swift": "/// `-plRoute` opens a page, `-plState a=1` sets state.\nlet x = \"-plResetStore\"\n",
    "ios/PraiseLineupUITests/BandUITests.swift": "final class BandUITests: UITestCase {}\n",
    "ios/PraiseLineupUITests/AdminUITests.swift": "final class AdminUITests: XCTestCase {}\nfinal class Helper {}\n",
}


def marked(name, body):
    return f"<!-- generated:{name} by ios/Tools/doc_blocks.py; run it with --write -->\n{body}<!-- /generated:{name} -->\n"


def tree(document, sources=None):
    root = tempfile.mkdtemp()
    subprocess.run(["git", "init", "-q"], cwd=root, check=True)  # baseline:allow-test-process the lint reads the tree through git
    for path, text in {**SOURCES, "README.md": document, **(sources or {})}.items():
        full = os.path.join(root, path)
        os.makedirs(os.path.dirname(full), exist_ok=True)
        with open(full, "w", encoding="utf-8") as fh:
            fh.write(text)
    return root


def run(root, *args):
    out = io.StringIO()
    with contextlib.redirect_stdout(out):
        status = blocks.main(root, args)
    return status, out.getvalue()


def readme(root):
    with open(os.path.join(root, "README.md"), encoding="utf-8") as fh:
        return fh.read()


RIGHT = {
    "extra-tests": "- `python3 a/test_one.py`\n- `python3 b/test_two.py`\n",
    "lint-steps": "- `biome`: `npx biome lint x.js`\n- `scan`: `python3 scan.py`\n",
    "launch-arguments": "- `-plResetStore`\n- `-plRoute`\n- `-plState`\n",
    "ui-suites": "- `AdminUITests`\n- `BandUITests`\n",
}


class BlockTests(unittest.TestCase):
    def test_each_block_kind_holds_what_the_tree_says(self):
        for name, body in RIGHT.items():
            with self.subTest(name):
                status, out = run(tree(marked(name, body)))
                self.assertEqual((status, out), (0, ""))

    def test_a_block_that_differs_fails_with_its_line(self):
        for name, body in RIGHT.items():
            with self.subTest(name):
                status, out = run(tree("Intro\n\n" + marked(name, body + "- a stale line\n")))
                self.assertEqual(status, 1)
                self.assertIn(f"README.md:3: block `{name}` differs from the tree", out)

    def test_a_list_the_tree_changed_makes_its_block_stale(self):
        root = tree(marked("extra-tests", RIGHT["extra-tests"]))
        with open(os.path.join(root, ".baseline/profile.json"), "w", encoding="utf-8") as fh:
            json.dump({**PROFILE, "extra_tests": PROFILE["extra_tests"] + ["python3 c/test_three.py"]}, fh)
        self.assertEqual(run(root)[0], 1)

    def test_write_repairs_a_block_and_leaves_the_rest(self):
        document = "Before text.\n\n" + marked("ui-suites", "old\n") + "\nAfter text.\n"
        root = tree(document)
        self.assertEqual(run(root, "--write"), (0, ""))
        self.assertEqual(readme(root), "Before text.\n\n" + marked("ui-suites", RIGHT["ui-suites"]) + "\nAfter text.\n")
        self.assertEqual(run(root), (0, ""))

    def test_an_unknown_block_name_fails(self):
        status, out = run(tree(marked("made-up", "x\n")))
        self.assertEqual(status, 1)
        self.assertIn("block `made-up` is not one this script writes", out)

    def test_an_unpaired_marker_fails(self):
        status, out = run(tree("<!-- generated:ui-suites by ios/Tools/doc_blocks.py; run it with --write -->\nno end\n"))
        self.assertEqual(status, 1)
        self.assertIn("a generated marker has no matching pair", out)

    def test_write_fails_on_an_unknown_name_and_an_unpaired_marker(self):
        self.assertEqual(run(tree(marked("made-up", "x\n")), "--write")[0], 1)
        self.assertEqual(run(tree("<!-- generated:ui-suites by ios/Tools/doc_blocks.py; run it with --write -->\n"), "--write")[0], 1)

    def test_a_block_in_any_document_is_checked_but_not_in_the_prd(self):
        root = tree("", {"docs/state-machines/x.md": marked("ui-suites", "old\n"), "docs/PRD.md": marked("ui-suites", "old\n")})
        status, out = run(root)
        self.assertEqual(status, 1)
        self.assertIn("docs/state-machines/x.md:1:", out)
        self.assertNotIn("PRD", out)

    def test_each_name_is_on_a_line_of_its_own(self):
        self.assertEqual(blocks.ui_suites(tree("")).count("\n"), 2)

    def test_a_document_without_blocks_passes(self):
        self.assertEqual(run(tree("Plain text with `-plRoute`.\n")), (0, ""))


if __name__ == "__main__":
    unittest.main()
