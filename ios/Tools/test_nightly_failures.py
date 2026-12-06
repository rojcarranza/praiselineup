#!/usr/bin/env python3
"""Tests for what a failed nightly run hands the first mate (PLS-813, part 1).

Intent (PLS-813's approved plan, part 1: "a fix within the hour"): the first failed full run on 24 November 2026 got its first fix
66 hours later, because nobody was told which tests failed or which commits came in. So a run writes failures.tsv (stage, test id,
message; a failed stage that named no test gets `-` for the id), the comment on issue #690 lists the failing test ids and the
commits since the last passed run, and the run's commit gets a commit status "nightly/full-run" on GitHub.

The failing tests are the two of the night of 20 November 2026, as xcresulttool read them (CRASHED_NIGHT_BUNDLE in
test_nightly_summary.py). gh-axi is a stand-in that records its arguments, so nothing reaches GitHub.
Run with: python3 ios/Tools/test_nightly_failures.py
"""

import json
import os
import subprocess
import sys
import tempfile
import unittest

from test_nightly_stop import SUMMARY, ScratchCheckouts, write
from test_nightly_summary import CRASHED_NIGHT_BUNDLE, XCRUN

ID_ONE = "AccountTests/testALaunchRefreshDoesNotSignAPersonBackInAfterTheySignedOut()"
ID_TWO = "AccountTests/testALaunchRefreshsLateRefusalDoesNotSignOutTheNextSession()"
STAGE = "App unit tests, Thread Sanitizer"

GH_AXI_RECORDS = """#!/bin/sh
echo "gh-axi $*" >> "$PL_MARKS"
"""
GH_AXI_REFUSES = """#!/bin/sh
echo 'error: Not Found'
echo 'code: NOT_FOUND'
exit 1
"""


def cli(*args, env=None):
    return subprocess.run([sys.executable, "-I", SUMMARY, *args], capture_output=True, text=True, env=env)


class FailuresFile(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        d = self.tmp.name
        os.mkdir(os.path.join(d, "bin"))
        write(os.path.join(d, "bin", "xcrun"), XCRUN)
        os.mkdir(os.path.join(d, "ui.xcresult"))
        with open(os.path.join(d, "summary.json"), "w") as f:
            json.dump(CRASHED_NIGHT_BUNDLE, f)
        self.failures = os.path.join(d, "failures.tsv")
        self.rows = os.path.join(d, "stages.tsv")
        self.env = dict(os.environ, PATH=os.path.join(d, "bin") + ":" + os.environ["PATH"],
                        PL_SUMMARY_JSON=os.path.join(d, "summary.json"), PL_NIGHTLY_FAILURES=self.failures)

    def row(self, name="UI tests, iPhone 18 Pro"):
        out = cli("row", name, os.path.join(self.tmp.name, "ui.xcresult"), os.path.join(self.tmp.name, "none.log"), "65", "0", env=self.env)
        self.assertEqual(out.returncode, 0, out.stderr)
        return out.stdout

    def lines(self):
        with open(self.failures) as f:
            return [line.split("\t") for line in f.read().splitlines()]

    def test_each_failing_test_gets_a_line_with_its_stage_and_its_id(self):
        self.row()
        self.assertEqual([l[:2] for l in self.lines()], [["UI tests, iPhone 18 Pro", ID_ONE], ["UI tests, iPhone 18 Pro", ID_TWO]])
        self.assertEqual(self.lines()[0][2], "Crash: PraiseLineup")

    def test_a_failed_stage_that_named_no_test_gets_one_line_with_a_dash(self):
        with open(self.rows, "w") as f:
            f.write(self.row())
            f.write("build\tfailed\t0\t0\t0\tthe app or its tests did not build; see build.log\n")
            f.write("Live sync tests\tpassed\t5\t0\t0\t\n")
        self.assertEqual(cli("failures", self.rows, self.failures, env=self.env).returncode, 0)
        self.assertEqual([l[:2] for l in self.lines()][2:], [["build", "-"]], "a stage with test lines or a passed stage got a dash line")
        self.assertEqual(len(self.lines()), 3)

    def test_a_run_that_passed_leaves_an_empty_file(self):
        with open(self.rows, "w") as f:
            f.write("build\tpassed\t1\t0\t0\t\n")
        cli("failures", self.rows, self.failures, env=self.env)
        self.assertEqual(open(self.failures).read(), "")

    def test_the_comment_lists_the_ids_and_the_range_of_a_failed_run_only(self):
        self.row()
        with open(self.rows, "w") as f:
            f.write(f"{STAGE}\tfailed\t1103\t2\t1\tx\n")
        range_text = "Commits since this Mac's last passed run: 4accbc4..d6a4f02 (2 commits)\n\n- d6a4f02 a change"
        text = cli("report", self.rows, "d6a4f02", "stamp", "/run", self.failures, range_text).stdout
        self.assertIn(f"- `{ID_ONE}` (UI tests, iPhone 18 Pro)", text)
        self.assertIn(f"- `{ID_TWO}` (UI tests, iPhone 18 Pro)", text)
        self.assertIn(range_text, text)
        with open(self.rows, "w") as f:
            f.write("build\tpassed\t1\t0\t0\t\n")
        passed = cli("report", self.rows, "d6a4f02", "stamp", "/run", self.failures, range_text).stdout
        self.assertNotIn("Commits since", passed)


    def test_the_inbox_note_names_each_failing_id_and_each_failed_stage(self):
        self.row()
        with open(self.failures, "a") as f:
            f.write("build\t-\tthe app did not build\n")
        words = cli("inbox-note", self.failures, "d6a4f02", "690", "/run", env=self.env).stdout.strip()
        self.assertEqual(words, f"Nightly full run failed at d6a4f02 (3 failures): {ID_ONE}; {ID_TWO}; build. "
                                "The comment on issue 690 lists them with the commit range; run folder /run.")


class CommitStatusAddress(unittest.TestCase):
    def test_the_slug_drops_the_dot_git_ending_of_either_kind_of_address(self):
        for url in ("git@github.com:rojcarranza/praiselineup.git", "https://github.com/rojcarranza/praiselineup.git",
                    "https://github.com/rojcarranza/praiselineup", "ssh://git@github.com/rojcarranza/praiselineup.git"):
            self.assertEqual(cli("slug", url).stdout.strip(), "rojcarranza/praiselineup", url)

    def test_an_address_that_is_not_github_gives_no_slug(self):
        self.assertEqual(cli("slug", "/tmp/scratch/app-origin.git").stdout.strip(), "")


class CommitStatus(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        d = self.tmp.name
        os.mkdir(os.path.join(d, "bin"))
        self.marks = os.path.join(d, "marks.txt")
        open(self.marks, "w").close()
        self.env = dict(os.environ, PATH=os.path.join(d, "bin") + ":/usr/bin:/bin", PL_MARKS=self.marks)
        self.rows = os.path.join(d, "stages.tsv")

    def status(self, rows, axi):
        write(os.path.join(self.tmp.name, "bin", "gh-axi"), axi)
        with open(self.rows, "w") as f:
            f.write(rows)
        return cli("status", self.rows, "rojcarranza/praiselineup", "a" * 40, "https://github.com/rojcarranza/praiselineup/issues/690", env=self.env)

    def test_a_failed_run_puts_a_failure_status_on_its_commit(self):
        out = self.status("build\tpassed\t1\t0\t0\t\nUI\tfailed\t3\t1\t0\tx\n", GH_AXI_RECORDS)
        self.assertEqual(out.returncode, 0, out.stdout)
        call = open(self.marks).read()
        self.assertIn(f"gh-axi api POST /repos/rojcarranza/praiselineup/statuses/{'a' * 40}", call)
        for field in ("state=failure", "context=nightly/full-run", "description=1 of 2 stages failed",
                      "target_url=https://github.com/rojcarranza/praiselineup/issues/690"):
            self.assertIn(field, call)

    def test_a_passed_run_puts_a_success_status(self):
        self.status("build\tpassed\t1\t0\t0\t\n", GH_AXI_RECORDS)
        call = open(self.marks).read()
        self.assertIn("state=success", call)
        self.assertIn("description=All 1 stages passed", call)

    def test_a_refusal_exits_nonzero_and_says_why(self):
        out = self.status("build\tpassed\t1\t0\t0\t\n", GH_AXI_REFUSES)
        self.assertEqual(out.returncode, 1)
        self.assertIn("error: Not Found code: NOT_FOUND", out.stdout)


class RunWritesTheHandOver(ScratchCheckouts):
    """The script's own glue, on a trial of a pushed commit whose Thread Sanitizer script fails: failures.tsv and the summary."""
    only = "tsan"
    app_files = {"ios/Tools/tsan_unit_tests.sh": "#!/bin/sh\necho 'error: the tests did not build'\nexit 65\n"}

    def test_the_summary_names_the_failed_stage_and_the_commits_since_the_last_passed_run(self):
        passed = self.git(self.app, "rev-parse", "HEAD").strip()
        write(os.path.join(self.app, "change.txt"), "a change\n")
        self.git(self.app, "add", "-A")
        self.git(self.app, "commit", "--quiet", "-m", "fix(ios): a change that came in after the passed run")
        self.git(self.app, "push", "--quiet", "origin", "main")
        old = os.path.join(self.home, "runs", "2026-11-22-000000")
        os.makedirs(old)
        write(os.path.join(old, "result"), f"passed {passed}\n")
        status, out = self.finish(self.start(self.env))
        self.assertEqual(status, 1, out)
        run = os.path.join(self.home, "runs", [n for n in os.listdir(os.path.join(self.home, "runs")) if n != "2026-11-22-000000"][0])
        with open(os.path.join(run, "failures.tsv")) as f:
            self.assertEqual([l.split("\t")[:2] for l in f.read().splitlines()], [[STAGE, "-"]])
        with open(os.path.join(run, "summary.md")) as f:
            text = f.read()
        self.assertIn(f"Commits since this Mac's last passed run: {passed[:7]}..", text)
        self.assertIn("(1 commits)", text)
        self.assertIn("- ", text.split("Commits since this Mac's last passed run")[1])
        self.assertIn("a change that came in after the passed run", text)


if __name__ == "__main__":
    unittest.main()
