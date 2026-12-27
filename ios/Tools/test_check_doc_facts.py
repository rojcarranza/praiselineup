#!/usr/bin/env python3
"""Tests ios/Tools/check_doc_facts.py, the check that fails a document naming something the tree does not have (PLS-1234, area 6).

Intent: a code span in a document that names a repository path, a test class or method, a -pl launch argument or a PL_ setting that the tree
lacks fails the lint, one finding each; the same words when the tree has them pass, also when a path is written from the app folder or a package; a placeholder, a URL, a glob that matches, and a
git-ignored file are not findings; docs/PRD.md is read like every other document; a document does not vouch for another. Run with: python3 ios/Tools/test_check_doc_facts.py
"""

import os
import subprocess
import sys
import tempfile
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import check_doc_facts as facts  # noqa: E402

SOURCES = {
    "ios/Tools/release.py": "x = 1\n",
    "ios/Tools/test_release.py": "class ReleaseNotesTests(unittest.TestCase):\n    def test_notes(self):\n        pass\n",
    "ios/PraiseLineup/App/LaunchState.swift": "/// `-plRoute` opens a page. PL_SPEED turns the speed build on.\nlet a = \"-plResetStore\"\n",
    "ios/PraiseLineupTests/Sync/SyncTests.swift": "final class SyncTests: XCTestCase {\n    func testOutboxEmpties() {}\n}\n",
    "ios/PraiseLineupTests/Store/StoreTests.swift": "@Suite struct StoreTests {\n    @Test func keepsSongsInOrder() {}\n}\n",
    "ios/PraiseLineup/Domain/FirstSongs.swift": "struct FirstSongs {}\n",
    "ios/PraiseLineupUITests/BandUITests.swift": "final class BandUITests: UITestCase {\n    func testBandPage() {}\n}\n",
    "ios/Packages/Domain/Tests/DomainTests/PadTests.swift": "final class PadTests: XCTestCase {\n    func testPadHoldsTheKey() {}\n}\n",
}


def tree(files, documents):
    root = tempfile.mkdtemp()
    subprocess.run(["git", "init", "-q"], cwd=root, check=True)
    for path, text in {".gitignore": "ios/Config/*.local.xcconfig\n", **SOURCES, **files, **documents}.items():
        full = os.path.join(root, path)
        os.makedirs(os.path.dirname(full), exist_ok=True)
        with open(full, "w", encoding="utf-8") as fh:
            fh.write(text)
    return root


def stale(document, files=None):
    return facts.findings(tree(files or {}, {"README.md": document}))


class FactTests(unittest.TestCase):
    def test_true_facts_pass(self):
        document = (
            "Run `python3 ios/Tools/release.py` or `release.py`, then `SyncTests/testOutboxEmpties` and `BandUITests`, "
            "with `-plRoute`, `-plResetStore` and `PL_SPEED`; `ReleaseNotesTests` and `-only-testing:PraiseLineupUITests/BandUITests`.\n"
        )
        self.assertEqual(stale(document), [])

    def test_a_moved_path_fails(self):
        found = stale("The script is `ios/Tools/old_release.py`.\n")
        self.assertEqual(len(found), 1)
        self.assertIn("path `ios/Tools/old_release.py`", found[0])
        self.assertTrue(found[0].startswith("README.md:1:"))

    def test_a_missing_bare_file_name_fails(self):
        self.assertEqual(len(stale("See `test_gone.py`.\n")), 1)

    def test_a_renamed_test_class_fails(self):
        found = stale("Run `SyncSuiteTests`.\n")
        self.assertEqual(len(found), 1)
        self.assertIn("test class `SyncSuiteTests`", found[0])

    def test_a_renamed_test_method_fails(self):
        found = stale("Run `SyncTests/testOutboxFlushes`.\n")
        self.assertEqual(len(found), 1)
        self.assertIn("test method `SyncTests/testOutboxFlushes`", found[0])
        self.assertEqual(len(stale("Run `testNoSuchThing`.\n")), 1)

    def test_a_python_test_that_is_gone_fails(self):
        self.assertEqual(len(stale("`ReleaseNotesTests` and `ReleaseGoneTests`.\n")), 1)

    def test_a_launch_argument_the_code_dropped_fails(self):
        found = stale("Start with `-plOldRoute home`.\n")
        self.assertEqual(len(found), 1)
        self.assertIn("launch argument `-plOldRoute`", found[0])

    def test_a_setting_the_code_dropped_fails(self):
        found = stale("Set `PL_GONE=1`.\n")
        self.assertEqual(len(found), 1)
        self.assertIn("setting `PL_GONE`", found[0])

    def test_one_finding_for_each_fact_in_a_fenced_block(self):
        found = stale("```sh\nsh ios/Tools/gone.sh -plGone\n```\n")
        self.assertEqual(len(found), 2)
        self.assertTrue(all(line.startswith("README.md:2:") for line in found))

    def test_a_document_does_not_vouch_for_another(self):
        root = tree({}, {"README.md": "Set `PL_ONLY_HERE`.\n", "docs/NOTES.md": "`PL_ONLY_HERE` is a setting.\n"})
        self.assertEqual(len(facts.findings(root)), 2)

    def test_what_is_not_a_fact_passes(self):
        document = (
            "`ios/<folder>/x.swift`, `https://example.com/ios/x`, `/Users/me/ios/x`, `ios/Tools/*.py`, `ios/Tools/release.py:12`, "
            "`ios/Tools/release.py#top`, `PL_`, and prose ios/Tools/gone.py outside a code span.\n"
        )
        self.assertEqual(stale(document), [])

    def test_a_path_written_from_the_app_folder_is_checked(self):
        self.assertEqual(stale("`Domain/FirstSongs.swift` and `PraiseLineup/Domain/FirstSongs.swift`.\n"), [])
        found = stale("`Domain/MovedSongs.swift`\n")
        self.assertEqual(len(found), 1)
        self.assertIn("path `Domain/MovedSongs.swift`", found[0])

    def test_a_swift_testing_method_is_checked_when_its_class_is_named(self):
        self.assertEqual(stale("`StoreTests/keepsSongsInOrder`\n"), [])
        found = stale("`StoreTests/keepsSongsInOrderNow`\n")
        self.assertEqual(len(found), 1)
        self.assertIn("test method `StoreTests/keepsSongsInOrderNow`", found[0])
        self.assertEqual(stale("`SyncTests.swift`\n"), [])

    def test_a_package_test_is_checked_as_an_app_test_is(self):
        # Issue #1262 moved tests that need only a package into its own Tests folder (ios/Packages/<package>/Tests/<package>Tests).
        self.assertEqual(stale("`PadTests` and `PadTests/testPadHoldsTheKey`\n"), [])
        found = stale("`PadTests/testPadLosesTheKey`\n")
        self.assertEqual(len(found), 1)
        self.assertIn("test method `PadTests/testPadLosesTheKey`", found[0])

    def test_a_packages_tests_folder_is_not_a_test_target(self):
        # TECH-SPEC section 16 names the backend's `Tests/AppTests/PushPayloads`, a folder in another repository, which is no test class.
        self.assertEqual(stale("`Tests/AppTests/PushPayloads`\n"), [])

    def test_a_git_ignored_file_is_not_a_finding(self):
        self.assertEqual(stale("`ios/Config/Google.local.xcconfig`\n"), [])
        self.assertEqual(len(stale("`ios/Config/Google.xcconfig`\n")), 1)

    def test_a_document_anywhere_is_read(self):
        root = tree({}, {"ios/PraiseLineupTests/Fixtures/README.md": "`testGone`\n", "docs/state-machines/x.md": "`ios/Tools/gone.py`\n"})
        self.assertEqual(sorted(line.split(":")[0] for line in facts.findings(root)),
                         ["docs/state-machines/x.md", "ios/PraiseLineupTests/Fixtures/README.md"])

    def test_a_glob_that_matches_nothing_fails(self):
        self.assertEqual(len(stale("`ios/Tools/nothing_*.py`\n")), 1)

    def test_a_stale_path_in_the_prd_fails(self):
        # The PRD is approved as a description of the app as it is, so its paths go stale like any other document's.
        root = tree({}, {"docs/PRD.md": "The listing is in `ios/Tools/release.py`.\nIt was in `ios/Tools/gone.py`.\n"})
        self.assertEqual(facts.findings(root),
                         ["docs/PRD.md:2: path `ios/Tools/gone.py` is not in the tree; fix the document, or point to where it lives"])

    def test_a_skill_and_the_ios_readme_are_read(self):
        root = tree({}, {".claude/skills/x/SKILL.md": "`ios/Tools/gone.py`\n", "ios/README.md": "`Tools/release.py` `Tools/gone.py`\n"})
        self.assertEqual(sorted(line.split(":")[0] for line in facts.findings(root)), [".claude/skills/x/SKILL.md", "ios/README.md"])


if __name__ == "__main__":
    unittest.main()
