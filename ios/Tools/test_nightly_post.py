#!/usr/bin/env python3
"""Tests for how the nightly run comments its summary on the results issue.

Intent (SCR-693, the captain's words: "yes, use gh-axi for all, don't ever use raw gh"): the post goes through gh-axi. gh-axi prints
its errors on stdout, as `error:` and `code:` lines, and exits 1, where gh wrote them on stderr, so the reason is read from stdout; a
Mac without gh-axi on the job's PATH says so; plain gh is never called.

Intent (issue #756): the fleet hears of a nightly run only from its comment on the results issue (#690), so a comment that fails says
why where people look: in the run log, in a notification and in `nightly_install.sh status`. The first run on a Mac with gh from
nix-darwin could not find gh, and the missing comment left only "could not comment on issue 690", without its reason, in the job's
error log. A comment that works still carries the summary, and status then says nothing about it.

Each test runs the real nightly_ui_tests.sh as ScratchCheckouts in test_nightly_stop.py does (a --ref trial of scratch clones, with
stand-ins for xcodebuild, xcrun, osascript and caffeinate) and a stand-in gh, or none on PATH, so nothing is posted anywhere.
Run with: python3 ios/Tools/test_nightly_post.py
"""

import os
import shutil
import subprocess
import unittest

from test_nightly_stop import TOOLS, ScratchCheckouts, write

# A stand-in in the shape of gh-axi 0.1.52's error when gh has no sign-in: `error:` and `code:` lines on stdout, nothing on stderr,
# exit 1 (the real error uses an em dash where this has a plain dash).
GH_AXI_REFUSES = """#!/bin/sh
echo "gh-axi $*" >> "$PL_MARKS"
echo 'error: GitHub auth required - run `gh auth login` first'
echo "code: AUTH_REQUIRED"
exit 1
"""
# Keeps the body it was given and prints the new comment's address.
GH_AXI_POSTS = """#!/bin/sh
echo "gh-axi $*" >> "$PL_MARKS"
while [ $# -gt 0 ]; do [ "$1" = --body-file ] && cp "$2" "$PL_MARKS.body"; shift; done
echo "https://github.com/rojcarranza/praiselineup/issues/690#issuecomment-1"
"""
# Plain gh must never be run: any call to it is marked, and the tests assert there is none.
GH_MUST_NOT_RUN = """#!/bin/sh
echo "plain gh $*" >> "$PL_MARKS"
exit 1
"""
LAUNCHCTL_NOTHING_LOADED = "#!/bin/sh\nexit 113\n"


class CommentsTheSummary(ScratchCheckouts):
    def run_and_read(self, axi=None, path=None):
        """Runs the trial with PL_NIGHTLY_ISSUE=690 and axi as the stand-in gh-axi (None: none on path, or on the test's PATH), then
        returns the run log, the marks the stand-ins left and what nightly_install.sh status prints for the run."""
        bins = os.path.join(self.tmp.name, "bin")
        write(os.path.join(bins, "gh"), GH_MUST_NOT_RUN)
        if axi:
            write(os.path.join(bins, "gh-axi"), axi)
        env = dict(self.env, PL_NIGHTLY_ISSUE="690")
        if path:
            env["PATH"] = path
        status, out = self.finish(self.start(env))
        self.assertEqual(status, 0, out)
        run = self.run_folder()
        with open(os.path.join(run, "run.log")) as f:
            log = f.read()
        # status reads the job's own folder, whose latest a full run of origin/main moves and this --ref trial leaves alone.
        home = os.path.join(self.tmp.name, "home")
        nightly = os.path.join(home, "Library", "Application Support", "PraiseLineup", "nightly")
        os.makedirs(nightly)
        os.symlink(run, os.path.join(nightly, "latest"))
        write(os.path.join(bins, "launchctl"), LAUNCHCTL_NOTHING_LOADED)
        shown = subprocess.run(["/bin/sh", os.path.join(TOOLS, "nightly_install.sh"), "status"], capture_output=True, text=True,
                               check=True, env=dict(env, HOME=home, PATH=bins + ":" + os.environ["PATH"])).stdout
        return log, "\n".join(self.marks_seen()), shown

    def test_a_comment_gh_axi_refuses_says_why_in_the_log_a_notification_and_status(self):
        log, marks, shown = self.run_and_read(axi=GH_AXI_REFUSES)
        why = "error: GitHub auth required - run `gh auth login` first code: AUTH_REQUIRED"
        self.assertIn("gh-axi issue comment 690", marks)
        self.assertIn(f"could not comment the summary on issue 690: {why}", log)
        notes = [line for line in marks.splitlines() if line.startswith("notification:") and "summary not posted" in line]
        self.assertEqual(len(notes), 1, marks)
        self.assertIn(why, notes[0])
        self.assertIn(f"could not comment the summary on issue 690: {why}", shown)
        self.assertNotIn("plain gh", marks)

    def test_without_gh_axi_on_path_the_reason_names_the_path(self):
        bins = os.path.join(self.tmp.name, "bin")
        path = bins + ":/usr/bin:/bin:/usr/sbin:/sbin"
        self.assertIsNone(shutil.which("gh-axi", path=path), "this test needs a PATH without gh-axi")
        log, marks, shown = self.run_and_read(path=path)
        self.assertIn(f"could not comment the summary on issue 690: gh-axi is not on PATH ({path})", log)
        self.assertTrue(any(line.startswith("notification:") and "summary not posted" in line and "gh-axi is not on PATH" in line
                            for line in marks.splitlines()), marks)
        self.assertIn("gh-axi is not on PATH", shown)
        self.assertNotIn("plain gh", marks, "with no gh-axi the post fell back to plain gh")

    def test_a_comment_that_works_carries_the_summary_and_status_stays_quiet(self):
        log, marks, shown = self.run_and_read(axi=GH_AXI_POSTS)
        with open(os.path.join(self.run_folder(), "summary.md")) as f:
            summary = f.read()
        with open(self.marks + ".body") as f:
            self.assertEqual(f.read(), summary)
        self.assertIn("gh-axi issue comment 690", marks)
        self.assertIn("commented the summary on issue 690", log)
        self.assertNotIn("could not comment", log)
        self.assertNotIn("summary not posted", marks)
        self.assertNotIn("could not comment", shown)
        self.assertNotIn("plain gh", marks)


if __name__ == "__main__":
    unittest.main()
