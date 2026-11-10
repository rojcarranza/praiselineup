#!/usr/bin/env python3
"""Tests that the Jubal rename (PLS-194 step 5) is complete in the files git tracks.

Intent (the captain's words: "rename all the chords, repositories, backend and all technical"): the Xcode
project, module and targets are Jubal, the design-system prefix is JB, settings are JB_, simulators are JB-,
and the nightly job and repository names are Jubal's. A slip back to an old name fails here.
Run with: python3 ios/Tools/test_jubal_names.py
"""

import os
import re
import subprocess
import unittest

ROOT = subprocess.run(["git", "rev-parse", "--show-toplevel"], capture_output=True, text=True, check=True,
                      cwd=os.path.dirname(os.path.abspath(__file__))).stdout.strip()

# Where old names are history, not code: delivered design files, the frozen prototype, old PRD rounds, this file.
HISTORY = ("design-system/", "docs/prototype/", "docs/redesign/", "docs/PRD.md", "docs/PROTOTYPE.md",
           "docs/DESIGN-BRIEF.md", "ios/ShotBaselines/", "ios/Tools/test_jubal_names.py")
OLD_NAMES = re.compile(r"PraiseEverywhere|PlaySkillfully|(?<![\w-])play-skillfully|\bPE(?=[A-Z][a-z])|\bPE_|(?<=_)PE_|\bPE-")


def read(path):
    with open(os.path.join(ROOT, path), encoding="utf-8") as fh:
        return fh.read()


def tracked():
    out = subprocess.run(["git", "ls-files", "-z"], capture_output=True, check=True, cwd=ROOT).stdout
    return [f for f in out.decode().split("\0") if f and not f.startswith(HISTORY)]


class JubalNames(unittest.TestCase):
    def test_no_tracked_path_carries_an_old_name(self):
        bad = [f for f in tracked() if OLD_NAMES.search(f)]
        self.assertEqual(bad, [])

    def test_no_tracked_text_carries_an_old_name(self):
        bad = []
        for f in tracked():
            if f.endswith((".png", ".jpg", ".ttf", ".otf", ".pdf", ".ico", ".mp4")):
                continue
            try:
                text = read(f)
            except (UnicodeDecodeError, FileNotFoundError, IsADirectoryError):
                continue
            for n, line in enumerate(text.splitlines(), 1):
                if OLD_NAMES.search(line):
                    bad.append(f"{f}:{n}: {line.strip()[:80]}")
        self.assertEqual(bad, [])

    def test_project_targets_and_scheme_are_jubal(self):
        proj = read("ios/Jubal.xcodeproj/project.pbxproj")
        for name in ("Jubal", "JubalTests", "JubalUITests", "JubalWidget"):
            self.assertRegex(proj, r"name = %s;" % name)
        self.assertTrue(os.path.exists(os.path.join(ROOT, "ios/Jubal.xcodeproj/xcshareddata/xcschemes/Jubal.xcscheme")))

    def test_nightly_job_has_the_jubal_label_and_retires_the_old_one(self):
        text = read("ios/Tools/nightly_install.sh")
        self.assertIn("label=com.rojcarranza.jubal.nightly", text)
        self.assertIn("bootout \"gui/$(id -u)/com.playskillfully.nightly\"", text)


if __name__ == "__main__":
    unittest.main()
