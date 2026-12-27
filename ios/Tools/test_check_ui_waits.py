#!/usr/bin/env python3
"""Tests ios/Tools/check_ui_waits.py, the check behind the fixed-wait rule (TECH-SPEC section 16, PLS-1234's UI launch part).

Intent: the 25 and 35 second sleeps of the server suites do not come back, no UI test launches the app with arguments of its own, none
presses a key past the shared helper and none waits for an element with XCTest's own wait, which looks first after a second (issue #1293): a UI test file with a fixed wait over 10 seconds, a launchArguments assignment, a typeKey or a waitForExistence fails the lint; short waits, waits for a condition and comments pass. Run with: python3 ios/Tools/test_check_ui_waits.py
"""

import contextlib
import io
import os
import sys
import tempfile
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import check_ui_waits as waits  # noqa: E402

PATH = "ios/PraiseLineupUITests/LineupServerGroupUITests.swift"


def lint(line):
    return waits.findings({PATH: f"final class A {{\n    func testB() {{\n        {line}\n    }}\n}}\n"})


class CheckUIWaitsTests(unittest.TestCase):
    def test_the_server_suites_old_sleeps_fail_with_their_line(self):
        for line in ["Thread.sleep(forTimeInterval: 35)", "Thread.sleep(forTimeInterval: 25)  // a try the proxy held",
                     "sleep(11)", "usleep(30_000_000)", "try await Task.sleep(for: .seconds(12))",
                     "try await Task.sleep(nanoseconds: 20_000_000_000)",
                     "RunLoop.current.run(until: Date().addingTimeInterval(15))"]:
            with self.subTest(line=line):
                bad = lint(line)
                self.assertEqual(len(bad), 1)
                self.assertTrue(bad[0].startswith(f"{PATH}:3: "))

    def test_short_waits_comments_and_condition_waits_pass(self):
        for line in ["Thread.sleep(forTimeInterval: 10)", "Thread.sleep(forTimeInterval: 0.25)", "sleep(2)", "usleep(500_000)",
                     "// Thread.sleep(forTimeInterval: 35)", "app.waitForSyncRound(timeout: 75)", "wait(row, 30, \"the row\")",
                     "RunLoop.current.run(until: Date().addingTimeInterval(0.25))"]:
            with self.subTest(line=line):
                self.assertEqual(lint(line), [])

    def test_a_launch_that_sets_its_own_arguments_fails_outside_the_launch_file(self):
        for line in ['app.launchArguments = ["-plRoute", "sunday"]', 'app.launchArguments += ["-plSilentAudio"]',
                     'app.launchArguments.removeAll { $0 == "-plResetStore" }', 'app.launchEnvironment["A"] = "1"']:
            with self.subTest(line=line):
                self.assertEqual(len(lint(line)), 1)
        self.assertEqual(waits.findings({waits.LAUNCH_FILE: "app.launchArguments = scenario.launchArguments(root: id)\n"}), [])
        self.assertEqual(lint("let all = scenario.launchArguments(root: dataRoot)"), [])

    def test_a_direct_key_press_fails_outside_the_key_helper(self):
        for line in ["app.typeKey(.rightArrow, modifierFlags: [])", 'editor.typeKey("z", modifierFlags: .command)']:
            with self.subTest(line=line):
                bad = lint(line)
                self.assertEqual(len(bad), 1)
                self.assertIn("harmless key", bad[0])
        self.assertEqual(waits.findings({waits.KEY_FILE: "typeKey(key, modifierFlags: modifiers)\n"}), [])
        self.assertEqual(lint('app.press(.escape, until: "stage mode stays") { true }'), [])
        self.assertEqual(lint("// app.typeKey(.escape, modifierFlags: [])"), [])

    def test_xctests_late_looking_wait_fails_and_the_shared_wait_passes(self):
        for line in ['XCTAssertTrue(app.buttons["Save"].waitForExistence(timeout: 5))', "_ = row.waitForExistence(",
                     "if open.waitForExistence (timeout: 2) { open.tap() }"]:
            with self.subTest(line=line):
                bad = lint(line)
                self.assertEqual(len(bad), 1)
                self.assertTrue(bad[0].startswith(f"{PATH}:3: "))
                self.assertIn("appears(within:)", bad[0])
        for line in ['XCTAssertTrue(app.buttons["Save"].appears(within: 5))', "XCTAssertTrue(sheet.waitForNonExistence(timeout: 5))",
                     "// row.waitForExistence(timeout: 5) looked a second late"]:
            with self.subTest(line=line):
                self.assertEqual(lint(line), [])

    def test_the_command_fails_on_a_planted_file_and_names_it(self):
        with tempfile.TemporaryDirectory() as repo:
            folder = os.path.join(repo, "ios", "PraiseLineupUITests")
            os.makedirs(folder)
            with open(os.path.join(folder, "PlantedUITests.swift"), "w", encoding="utf-8") as fh:
                fh.write("final class P {\n    func t() { Thread.sleep(forTimeInterval: 35) }\n}\n")
            out = io.StringIO()
            with contextlib.redirect_stdout(out):
                code = waits.main(repo)
        self.assertEqual(code, 1)
        self.assertIn("ios/PraiseLineupUITests/PlantedUITests.swift:2:", out.getvalue())


if __name__ == "__main__":
    unittest.main()
