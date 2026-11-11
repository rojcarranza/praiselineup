#!/usr/bin/env python3
"""Tests that the rename to PraiseLineup (PLS-232 piece 7) is complete in the files git tracks.

Intent (the captain's words: "we're going to change the app name again into praise lineup ... change all the repos,
infras, chords"): the Xcode project, module and targets are PraiseLineup, the code prefix is PL, the lower-case helpers
are pl, settings are PL_, simulators are PL-, and the nightly job is com.rojcarranza.praiselineup.nightly. A slip back
to any earlier name (Praise Everywhere, Play Skillfully, Jubal, JB, the lower-case pe helpers) fails here.
Run with: python3 ios/Tools/test_old_names.py
"""

import os
import re
import subprocess
import unittest

ROOT = subprocess.run(["git", "rev-parse", "--show-toplevel"], capture_output=True, text=True, check=True,
                      cwd=os.path.dirname(os.path.abspath(__file__))).stdout.strip()

# Where old names are history, not code: delivered design files (piece 9 adopts the new lockup), the frozen prototype,
# old PRD rounds, this file and the identity test that names old ids to refuse them. TECH-SPEC.md and iphone-and-testflight.md are swept by piece 10 of PLS-232.
HISTORY = ("design-system/", "docs/prototype/", "docs/redesign/", "docs/PRD.md", "docs/PROTOTYPE.md",
           "docs/DESIGN-BRIEF.md", "ios/ShotBaselines/", "ios/Tools/test_old_names.py", "ios/PraiseLineupTests/PraiseLineupIdentityTests.swift",
           "docs/TECH-SPEC.md", "docs/iphone-and-testflight.md")
OLD_NAMES = re.compile(
    r"PraiseEverywhere|PlaySkillfully|(?<![\w-])play-skillfully|\bPE(?=[A-Z][a-z])|\bPE_|(?<=_)PE_|\bPE-"
    r"|[Jj]ubal|(?<![A-Za-z0-9])JB(?![a-z0-9])|(?<![A-Za-z0-9])pe(?=[A-Z])")
# Lines that must name an old thing: the delivered design files that keep the old file names until piece 9 adopts the
# new lockup, the nightly job labels the installer takes off launchd, and the rule that names the old names.
ALLOWED = re.compile(r"jubal-lockup|Jubal Design System|com\.rojcarranza\.jubal\.nightly|must not come back")


def read(path):
    with open(os.path.join(ROOT, path), encoding="utf-8") as fh:
        return fh.read()


def tracked():
    out = subprocess.run(["git", "ls-files", "-z"], capture_output=True, check=True, cwd=ROOT).stdout
    return [f for f in out.decode().split("\0") if f and not f.startswith(HISTORY)]


class OldNames(unittest.TestCase):
    def test_no_tracked_path_carries_an_old_name(self):
        bad = [f for f in tracked() if OLD_NAMES.search(f)]
        self.assertEqual(bad, [])

    def test_no_tracked_text_carries_an_old_name(self):
        bad = []
        for f in tracked():
            if f.endswith((".png", ".jpg", ".ttf", ".otf", ".pdf", ".ico", ".mp4", ".svg")):
                continue
            try:
                text = read(f)
            except (UnicodeDecodeError, FileNotFoundError, IsADirectoryError):
                continue
            for n, line in enumerate(text.splitlines(), 1):
                if OLD_NAMES.search(line) and not ALLOWED.search(line):
                    bad.append(f"{f}:{n}: {line.strip()[:80]}")
        self.assertEqual(bad, [])

    def test_project_targets_and_scheme_are_praiselineup(self):
        proj = read("ios/PraiseLineup.xcodeproj/project.pbxproj")
        for name in ("PraiseLineup", "PraiseLineupTests", "PraiseLineupUITests", "PraiseLineupWidget"):
            self.assertRegex(proj, r"name = %s;" % name)
        self.assertTrue(os.path.exists(os.path.join(
            ROOT, "ios/PraiseLineup.xcodeproj/xcshareddata/xcschemes/PraiseLineup.xcscheme")))

    def test_nightly_job_has_the_praiselineup_label_and_retires_the_old_ones(self):
        text = read("ios/Tools/nightly_install.sh")
        self.assertIn("label=com.rojcarranza.praiselineup.nightly", text)
        self.assertIn("com.playskillfully.nightly com.rojcarranza.jubal.nightly", text)


if __name__ == "__main__":
    unittest.main()
