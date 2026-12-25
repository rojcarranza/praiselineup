#!/usr/bin/env python3
"""Tests for how the full run tells people its result: the comment on the results issue and the note in Infinitary's inbox.

Intent (SCR-693, the captain's words: "yes, use gh-axi for all, don't ever use raw gh"): the post goes through gh-axi. gh-axi prints
its errors on stdout, as `error:` and `code:` lines, and exits 1, where gh wrote them on stderr, so the reason is read from stdout; a
Mac without gh-axi on the run's PATH says so; plain gh is never called.

Intent (issue #756): the fleet hears of a nightly run only from its comment on the results issue (#690), so a comment that fails says
why where people look: in the run log, in a notification and in `not-posted` in the run folder. The first run on a Mac with gh from
nix-darwin could not find gh, and the missing comment left only "could not comment on issue 690", without its reason, in the job's
error log. A comment that works still carries the summary, and leaves no `not-posted`.

Intent (issue #1090): the app hears of no issue comment, so a failed full run tells the first mate through a note in Infinitary's
inbox. On 7 December 2026 the inbox refused the note, because its source, "praiselineup nightly", was more than one word, and no failed
night reached the first mate. So the inbox takes the note a failed run sends.

Intent (PL-61, the captain's choice "Run it before each TestFlight upload, never on a schedule"): the run started by hand does all the
scheduled one did: it starts at once, claims nothing, and puts its summary on issue 690 and its commit status on the commit, with
no environment a job would have set.

Each test runs the real nightly_ui_tests.sh as ScratchCheckouts in test_nightly_stop.py does (a --ref trial of scratch clones, with
stand-ins for xcodebuild, xcrun, osascript and caffeinate) and a stand-in gh, or none on PATH, so nothing is posted anywhere; the inbox
test runs a whole --ref run whose build fails, in front of a stand-in infinitary-axi, so nothing reaches the real inbox.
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
BUILD_FAILS = '#!/bin/sh\necho "** TEST BUILD FAILED **"\nexit 65\n'
# infinitary-axi in front of an inbox that checks a note as Infinitary 0.8.15's does (src/core/integrations/providers/inbox.ts there):
# `note [--request-id <id>] [--source <name>] "<words>"`, where the request id and the source are each one word of letters, digits and
# . _ : @ / + -, at most 128. A note outside that is refused in the words and code the real command gave on 7 December 2026; a note it
# takes is a line in $PL_MARKS.
INFINITARY_AXI_INBOX = r"""#!/usr/bin/env python3
import os, re, sys
word = re.compile(r"[A-Za-z0-9._:@/+-]{1,128}")
args, named, words = sys.argv[2:], {}, []
while args:
    if args[0] in ("--request-id", "--source"):
        named[args[0][2:]], args = args[1], args[2:]
    else:
        words, args = words + [args[0]], args[1:]
for flag, name in (("request-id", "request id"), ("source", "source")):
    if flag in named and not word.fullmatch(named[flag]):
        print(f'error: "The {name} is one word of letters, digits and . _ : @ / + -, at most 128."')
        print("code: REFUSED")
        sys.exit(1)
with open(os.environ["PL_MARKS"], "a") as m:
    m.write(f"inbox took: source {named.get('source')}, request id {named.get('request-id')}: {' '.join(words)}\n")
print("event: ev-3f9a1c2b7d4e")
print("recorded: true")
print("listening: 1")
"""


class CommentsTheSummary(ScratchCheckouts):
    def run_and_read(self, axi=None, path=None):
        """Runs the trial with PL_NIGHTLY_ISSUE=690 and axi as the stand-in gh-axi (None: none on path, or on the test's PATH), then
        returns the run log, the marks the stand-ins left and what the run's not-posted file holds ("" when it has none)."""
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
        not_posted = os.path.join(run, "not-posted")
        shown = ""
        if os.path.exists(not_posted):
            with open(not_posted) as f:
                shown = f.read()
        return log, "\n".join(self.marks_seen()), shown

    def test_a_comment_gh_axi_refuses_says_why_in_the_log_a_notification_and_not_posted(self):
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

    def test_a_comment_that_works_carries_the_summary_and_leaves_nothing_not_posted(self):
        log, marks, shown = self.run_and_read(axi=GH_AXI_POSTS)
        with open(os.path.join(self.run_folder(), "summary.md")) as f:
            summary = f.read()
        with open(self.marks + ".body") as f:
            self.assertEqual(f.read(), summary)
        self.assertIn("gh-axi issue comment 690", marks)
        self.assertIn("commented the summary on issue 690", log)
        self.assertNotIn("could not comment", log)
        self.assertNotIn("summary not posted", marks)
        self.assertEqual(shown, "", "a comment that worked left a not-posted")
        self.assertNotIn("plain gh", marks)


class NotesAFailedRunInTheInbox(ScratchCheckouts):
    """A whole --ref run whose build fails, so it ends in seconds with a failed result, as a failed night ends with one."""
    only = ""
    xcodebuild = BUILD_FAILS

    def test_the_inbox_takes_the_note_of_a_failed_run(self):
        write(os.path.join(self.tmp.name, "bin", "infinitary-axi"), INFINITARY_AXI_INBOX)
        status, out = self.finish(self.start(self.env))
        self.assertEqual(status, 1, out)    # the stand-in build failed, so the run failed
        run = self.run_folder()
        with open(os.path.join(run, "result")) as f:
            self.assertTrue(f.read().startswith("failed "))
        took = [line for line in self.marks_seen() if line.startswith("inbox took: ")]
        self.assertEqual(len(took), 1, self.marks_seen())
        with open(os.path.join(run, "run.log")) as f:
            self.assertIn("noted the failed run in the Infinitary inbox", f.read())
        not_posted = os.path.join(run, "not-posted")
        if os.path.exists(not_posted):
            with open(not_posted) as f:
                self.fail(f"the run says something was not posted: {f.read()}")


GITHUB_URL = "https://github.com/example/praiselineup.git"


class AFullRunByHand(ScratchCheckouts):
    """nightly_ui_tests.sh with no arguments, as a release starts it, in a clone whose origin git reaches under a GitHub address. The
    build fails, so the run ends in seconds with a result. PL_NIGHTLY_ISSUE is not set, as ScratchCheckouts leaves it."""
    xcodebuild = BUILD_FAILS

    def setUp(self):
        super().setUp()
        bins = os.path.join(self.tmp.name, "bin")
        write(os.path.join(bins, "gh-axi"), GH_AXI_POSTS)
        write(os.path.join(bins, "infinitary-axi"), INFINITARY_AXI_INBOX)
        origin = os.path.join(self.tmp.name, "app-origin.git")
        self.git(self.tmp.name, "config", "--file", self.env["GIT_CONFIG_GLOBAL"], f"url.{origin}.insteadOf", GITHUB_URL)
        self.git(self.app, "remote", "set-url", "origin", GITHUB_URL)

    def run_it(self, *args, **env):
        done = subprocess.run(["/bin/sh", os.path.join(self.app, "ios/Tools/nightly_ui_tests.sh"), *args], env=dict(self.env, **env),
                              capture_output=True, text=True, timeout=240)
        return done.returncode, done.stdout + done.stderr

    def gh_calls(self):
        return [m for m in self.marks_seen() if m.startswith("gh-axi ")]

    def test_it_comments_on_issue_690_and_puts_only_its_final_status(self):
        status, out = self.run_it()
        self.assertEqual(status, 1, out)    # the stand-in build failed
        commit = self.git(self.app, "rev-parse", "HEAD").strip()
        with open(os.path.join(self.run_folder(), "result")) as f:
            self.assertEqual(f.read(), f"failed {commit}\n")
        calls = self.gh_calls()
        self.assertEqual(len(calls), 2, calls)    # no claim is read or written before the comment and the status
        comment, put = calls
        self.assertTrue(comment.startswith("gh-axi issue comment 690 "), comment)
        self.assertTrue(put.startswith(f"gh-axi api POST /repos/example/praiselineup/statuses/{commit} "), put)
        self.assertIn("state=failure", put)

    def test_an_empty_issue_posts_no_comment(self):
        self.run_it(PL_NIGHTLY_ISSUE="")
        self.assertEqual([c for c in self.gh_calls() if " issue comment " in c], [])

    def test_a_trial_of_one_stage_posts_nothing(self):
        self.run_it("--only", "tsan")
        self.assertFalse(os.path.exists(os.path.join(self.run_folder(), "result")), "a trial wrote a result for upload")
        self.assertEqual(self.gh_calls(), [])

    def test_a_mac_without_the_signing_file_has_no_mac_smoke_row(self):
        # PL-61: the run leaves the Mac smoke check out where the Mac cannot sign it.
        self.run_it("--no-post")
        self.assertEqual([r for r in self.stages() if r[0] == "Mac smoke check"], [])
        with open(os.path.join(self.run_folder(), "run.log")) as f:
            self.assertIn("Mac smoke check left out: no mac-smoke-signing file", f.read())


if __name__ == "__main__":
    unittest.main()
