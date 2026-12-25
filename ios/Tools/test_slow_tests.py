#!/usr/bin/env python3
"""Tests for slow_tests.py: which groups of slow unit tests a run takes.

Intent (the owner's ask to develop faster, their choice that "the 16 slowest run when their code changes, and nightly", later "plus any full run that remains"): a branch
that changes a group's code runs that group, a branch that changes none runs none, and a fault in telling what changed runs them all.
The full run's side of the choice is in test_gate_unit_tests.py.

Each selection runs the real script against a scratch git repository holding files at this repository's own paths.

Run with: python3 ios/Tools/test_slow_tests.py
"""

import os
import re
import shutil
import subprocess
import sys
import tempfile
import unittest

TOOLS = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.dirname(os.path.dirname(TOOLS))
sys.path.insert(0, TOOLS)
import slow_tests  # noqa: E402

SETTINGS = "ios/PraiseLineup/Screens/Settings/SettingsScreen.swift"
FIT = "ios/PraiseLineup/Screens/Song/ChartFit.swift"
CHORD = "ios/Packages/ChordKit/Sources/ChordKit/Chord.swift"
TUNER = "ios/Packages/PracticeAudio/Sources/PracticeAudio/Tuner.swift"


class Selection(unittest.TestCase):
    def setUp(self):
        self.repo = os.path.realpath(tempfile.mkdtemp(prefix="slow-tests-"))
        self.addCleanup(shutil.rmtree, self.repo, True)
        self.git("init", "-q", "-b", "main")
        for path in (SETTINGS, FIT, CHORD, TUNER):
            self.write(path, "// as on main\n")
        os.makedirs(os.path.join(self.repo, "ios", "Tools"), exist_ok=True)
        shutil.copy(os.path.join(TOOLS, "slow_tests.py"), os.path.join(self.repo, "ios", "Tools"))
        self.commit()
        self.git("update-ref", "refs/remotes/origin/main", "HEAD")
        self.git("switch", "-q", "-c", "inf/branch")

    def git(self, *args):
        who = ["-c", "user.name=Test", "-c", "user.email=test@example.invalid", "-c", "commit.gpgsign=false", "-c", "core.hooksPath=/dev/null"]
        env = {k: v for k, v in os.environ.items() if not k.startswith("GIT_")}
        subprocess.run(["git", "-C", self.repo, *who, *args], check=True, capture_output=True, env=env)

    def write(self, path, text):
        full = os.path.join(self.repo, path)
        os.makedirs(os.path.dirname(full), exist_ok=True)
        with open(full, "w") as f:
            f.write(text)

    def commit(self):
        self.git("add", "-A")
        self.git("commit", "-q", "-m", "change")

    def answer(self):
        env = {k: v for k, v in os.environ.items() if not k.startswith("GIT_")}
        done = subprocess.run([sys.executable, "-B", os.path.join(self.repo, "ios", "Tools", "slow_tests.py")],
                              capture_output=True, text=True, env=env, timeout=30, check=True)
        return done.stdout.strip()

    def test_a_branch_that_changes_no_covered_code_takes_none(self):
        self.write(SETTINGS, "// changed\n")
        self.commit()
        self.assertEqual(self.answer(), "")

    def test_a_committed_change_brings_back_its_group(self):
        self.write(FIT, "// changed\n")
        self.commit()
        self.assertEqual(self.answer(), "chart")

    def test_an_unstaged_change_and_a_new_file_count_before_any_commit(self):
        self.write(TUNER, "// changed\n")
        self.write("ios/PraiseLineup/Import/NewReader.swift", "// new\n")
        self.assertEqual(self.answer(), "tuner,imports")

    def test_shared_chord_code_brings_back_every_group_that_reads_it(self):
        self.write(CHORD, "// changed\n")
        self.commit()
        self.assertEqual(self.answer(), "chart,tuner,imports")

    def test_a_file_moved_out_of_covered_code_still_counts(self):
        self.git("mv", FIT, "ios/PraiseLineup/Screens/Settings/Fit.swift")
        self.commit()
        self.assertEqual(self.answer(), "chart")

    def test_a_change_to_the_selection_itself_takes_every_group(self):
        with open(os.path.join(self.repo, "ios", "Tools", "slow_tests.py"), "a") as f:
            f.write("# changed\n")
        self.assertEqual(self.answer(), "chart,tuner,imports")

    def test_what_main_gained_since_the_branch_left_it_does_not_count(self):
        self.git("switch", "-q", "main")
        self.write(FIT, "// changed on main\n")
        self.commit()
        self.git("update-ref", "refs/remotes/origin/main", "HEAD")
        self.git("switch", "-q", "inf/branch")
        self.assertEqual(self.answer(), "")

    def test_without_origin_main_every_slow_test_runs(self):
        self.git("update-ref", "-d", "refs/remotes/origin/main")
        self.assertEqual(self.answer(), "all")


class TheLists(unittest.TestCase):
    def test_every_covered_path_is_in_the_repository(self):
        """A renamed or moved file would otherwise stop bringing its group back, with nothing failing."""
        files = [os.path.relpath(os.path.join(folder, name), REPO) for folder, _, names in os.walk(os.path.join(REPO, "ios")) for name in names]
        covered = slow_tests.ALWAYS + [path for paths in slow_tests.GROUPS.values() for path in paths]
        self.assertEqual([path for path in covered if not any(f.startswith(path) for f in files)], [])

    def test_the_tests_know_the_groups_the_script_names(self):
        """A group only one side knows would be skipped on every run that does not ask for all."""
        with open(os.path.join(REPO, "ios", "PraiseLineupTests", "Support", "SlowTests.swift")) as f:
            cases = re.search(r"^ +case ([a-z, ]+)$", f.read(), re.M).group(1)
        self.assertEqual(cases.split(", "), list(slow_tests.GROUPS))


if __name__ == "__main__":
    unittest.main()
