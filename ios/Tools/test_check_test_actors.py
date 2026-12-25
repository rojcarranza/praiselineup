#!/usr/bin/env python3
"""Tests ios/Tools/check_test_actors.py, the check behind the test-writing rule (TECH-SPEC section 16, item 9 of PLS-1091).

Intent: a new unit test file that uses XCTest with no main-actor test fails the lint; main-actor XCTest, Swift Testing files and
today's files (listed in ios/Tools/known_findings.tsv) pass. Run with: python3 ios/Tools/test_check_test_actors.py
"""

import contextlib
import io
import os
import sys
import tempfile
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import check_test_actors as actors  # noqa: E402

PLAIN_XCTEST = """import XCTest
@testable import PraiseLineup

final class PadMathTests: XCTestCase {
    func testAddsTwo() { XCTAssertEqual(1 + 1, 2) }
}
"""
MAIN_ACTOR_XCTEST = """import XCTest
@testable import PraiseLineup

@MainActor
final class ProfileScreenTests: XCTestCase {
    func testShowsName() { XCTAssertTrue(true) }
}
"""
SWIFT_TESTING = """import Testing
@testable import PraiseLineup

@Suite struct ScaleTests {
    @Test(arguments: [1, 2]) func doubles(n: Int) { #expect(n * 2 > n) }
}
"""
BASE = """import XCTest

@MainActor
class SyncTestCase: XCTestCase {}
"""
SUBCLASS = """import XCTest

final class SyncSaveTests: SyncTestCase {
    func testSaves() {}
}
"""


class CheckTestActorsTests(unittest.TestCase):
    def test_a_plain_xctest_file_fails(self):
        bad = actors.findings({"ios/PraiseLineupTests/Domain/PadMathTests.swift": PLAIN_XCTEST})
        self.assertEqual(len(bad), 1)
        self.assertTrue(bad[0].startswith("ios/PraiseLineupTests/Domain/PadMathTests.swift:1: "))

    def test_main_actor_xctest_swift_testing_and_a_subclass_of_a_main_actor_base_pass(self):
        files = {"a/ProfileScreenTests.swift": MAIN_ACTOR_XCTEST, "a/ScaleTests.swift": SWIFT_TESTING,
                 "a/SyncTestCase.swift": BASE, "a/SyncSaveTests.swift": SUBCLASS}
        self.assertEqual(actors.findings(files), [])

    def test_a_subclass_of_a_base_with_no_main_actor_fails(self):
        files = {"a/SyncTestCase.swift": BASE.replace("@MainActor\n", ""), "a/SyncSaveTests.swift": SUBCLASS}
        self.assertEqual(len(actors.findings(files)), 2)

    def test_the_command_fails_on_a_planted_file_and_names_it(self):
        with tempfile.TemporaryDirectory() as repo:
            folder = os.path.join(repo, "ios", "PraiseLineupTests", "Domain")
            os.makedirs(folder)
            with open(os.path.join(folder, "PlantedTests.swift"), "w", encoding="utf-8") as fh:
                fh.write(PLAIN_XCTEST)
            out = io.StringIO()
            with contextlib.redirect_stdout(out):
                code = actors.main(repo)
        self.assertEqual(code, 1)
        self.assertIn("ios/PraiseLineupTests/Domain/PlantedTests.swift:1:", out.getvalue())

    def test_the_command_reads_a_packages_tests_too(self):
        # Issue 1262 moved the tests that need no app into the local packages' test targets; the rule follows them there.
        with tempfile.TemporaryDirectory() as repo:
            folder = os.path.join(repo, "ios", "Packages", "Domain", "Tests", "DomainTests")
            os.makedirs(folder)
            os.makedirs(os.path.join(repo, "ios", "PraiseLineupTests"))
            with open(os.path.join(folder, "PlantedTests.swift"), "w", encoding="utf-8") as fh:
                fh.write(PLAIN_XCTEST)
            out = io.StringIO()
            with contextlib.redirect_stdout(out):
                code = actors.main(repo)
        self.assertEqual(code, 1)
        self.assertIn("ios/Packages/Domain/Tests/DomainTests/PlantedTests.swift:1:", out.getvalue())


if __name__ == "__main__":
    unittest.main()
