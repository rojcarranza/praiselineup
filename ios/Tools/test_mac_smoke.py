#!/usr/bin/env python3
"""Tests for mac_smoke.py's verdict: what fails a Mac smoke check.

Intent (PLS-1119, "I want you to start fixing praise lineup from my mac desktop so i can also app in my macbook, this should be
part of testing as well"): the check fails on the crash a Mac showed, on a launch that never finishes, and on a panel in the code
that no launch opened. The crash line is the one a Mac wrote when the Sign in panel stopped 0.3.0.

No app is built, signed or launched. Run with: python3 ios/Tools/test_mac_smoke.py
"""

import os
import tempfile
import unittest

import mac_smoke

CRASH = ("SwiftUICore/Environment+Objects.swift:34: Fatal error: No Observable object of type AccountModel found. "
         "A View.environmentObject(_:) for AccountModel may be missing as an ancestor of this view.")


class Verdict(unittest.TestCase):
    def test_a_fatal_error_fails_and_names_the_panel_being_opened(self):
        opened, problem = mac_smoke.judge(f"PL-SMOKE opening SignInSheet.swift:119 0\n{CRASH}\n")
        self.assertEqual(opened, set())
        self.assertIn("No Observable object of type AccountModel found", problem)
        self.assertIn("SignInSheet.swift:119", problem)

    def test_a_launch_that_never_finishes_fails(self):
        _, problem = mac_smoke.judge("PL-SMOKE opening SettingsScreen.swift:280 0\nPL-SMOKE opened SettingsScreen.swift:280\n")
        self.assertIsNotNone(problem)

    def test_a_finished_walk_passes_with_the_panels_it_drew(self):
        opened, problem = mac_smoke.judge("PL-SMOKE opening SettingsScreen.swift:280 0\nPL-SMOKE opened SettingsScreen.swift:280\nPL-SMOKE done\n")
        self.assertEqual((opened, problem), ({"SettingsScreen.swift:280"}, None))


class Coverage(unittest.TestCase):
    def sites(self, source):
        with tempfile.TemporaryDirectory() as folder:
            with open(os.path.join(folder, "SettingsScreen.swift"), "w") as f:
                f.write(source)
            return mac_smoke.panel_sites(folder)

    def test_a_new_panel_no_launch_opens_fails(self):
        sites = self.sites("body\n    .plSheet(isPresented: $handingOver) { HandOverSheet() }\n    // .plSheet( in a comment\n")
        self.assertEqual(list(sites), ["SettingsScreen.swift:2"])
        self.assertEqual(len(mac_smoke.coverage(sites, set(), {})), 1)
        self.assertEqual(mac_smoke.coverage(sites, {"SettingsScreen.swift:2"}, {}), [])

    def test_an_excused_panel_passes_and_a_stale_excuse_fails(self):
        sites = self.sites(".plFullScreenCover(isPresented: $showScanner) {\n")
        excused = {("SettingsScreen.swift", "$showScanner"): "a Mac has no document camera"}
        self.assertEqual(mac_smoke.coverage(sites, set(), excused), [])
        self.assertEqual(len(mac_smoke.coverage({}, set(), excused)), 1)


if __name__ == "__main__":
    unittest.main()
