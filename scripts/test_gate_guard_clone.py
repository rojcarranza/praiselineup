#!/usr/bin/env python3
"""A crewmate's clone: .githooks/pre-push lets origin take a branch only at a commit the gate passed.

Why these tests exist: a crew push runs the gate as a check only, with its AI steps and its own push
step skipped, then pushes the same commit with git push origin <branch> (AGENTS.md, "The no-mistakes
gate"). The hook is all that stands between that push and a commit the gate never checked, or one
whose checks failed or did not run. Release tags keep their own path to origin (ios/Tools/release.py
upload). Run with the other gate guard tests: python3 scripts/test-gate-guard.py
"""

import os
import unittest

from gate_guard_scratch import Scratch, clean_env, git, write, make_repo, REPO, GIT_HOOKS

# A task branch as the crew names them.
TASK_BRANCH = "inf/baseline-rollout-de50"


# The stand-in for no-mistakes in a crewmate's clone: `no-mistakes axi status --branch <b>` prints
# the gate's record for <b>, from $NM_RECORD when <b> is $NM_RECORD_BRANCH, else the record of a
# branch the gate never ran. Both records were read from this project's gate (scripts/testdata).
STAND_IN_NO_MISTAKES = """#!/bin/sh
[ "$1 $2 $3" = "axi status --branch" ] || exit 2
# Read whatever stdin holds, as a command may: the hook must not hand it git's list of refs.
cat > /dev/null
if [ -n "${NM_RECORD:-}" ] && [ "$4" = "${NM_RECORD_BRANCH:-}" ]; then cat "$NM_RECORD"; else cat "%s"; fi
"""
TESTDATA = os.path.join(REPO, "scripts", "testdata")
# The gate's record of a run that passed, as it stood after the run: the commit it checked is its head_sha.
PASSED_RUN = os.path.join(TESTDATA, "gate-run-passed.toon")
PASSED_SHA = "24ecd7c68c5902f582f6755e99e3aa430bcbfa97"
# A check-only run's record whose head_sha the gate printed in quotes, as its TOON output does for a
# value that starts like a number (a commit starting with 0 and a digit).
QUOTED_RUN = os.path.join(TESTDATA, "gate-run-passed-quoted.toon")
QUOTED_SHA = "0601a74146362aba96288ae34c866a48b7d60181"


class CloneHooks(Scratch):
    """.githooks in a crewmate's clone: pushes to the gate pass, and origin takes a branch only at
    the commit a passed gate run checked, and new release tags; commits run as before."""

    def setUp(self):
        super().setUp()
        self.clone = make_repo(os.path.join(self.scratch, "clone"), self.env)
        for name in ("origin", "no-mistakes"):
            bare = os.path.join(self.scratch, name + ".git")
            git(None, "init", "-q", "--bare", bare, env=self.env)
            git(self.clone, "remote", "add", name, bare, env=self.env)
        git(self.clone, "config", "core.hooksPath", GIT_HOOKS, env=self.env)
        git(self.clone, "checkout", "-qb", TASK_BRANCH, env=self.env)
        self.bin = os.path.join(self.scratch, "bin")
        os.makedirs(self.bin)
        write(os.path.join(self.bin, "no-mistakes"), STAND_IN_NO_MISTAKES % os.path.join(TESTDATA, "gate-run-none.toon"))
        os.chmod(os.path.join(self.bin, "no-mistakes"), 0o755)
        self.record = None

    def env_for(self, marker):
        env = clean_env(self.scratch, marker)
        env["PATH"] = self.bin + os.pathsep + env["PATH"]
        if self.record:
            env["NM_RECORD"], env["NM_RECORD_BRANCH"] = self.record
        return env

    def gate_ran(self, branch=TASK_BRANCH, record=PASSED_RUN, sha=PASSED_SHA, **changes):
        """The gate's newest run for `branch` checked the clone's HEAD: the passed run's record,
        at this commit, with the given lines changed (old line -> new line)."""
        with open(record) as f:
            text = f.read().replace(sha, git(self.clone, "rev-parse", "HEAD", env=self.env).stdout.strip())
        for old, new in changes.items():
            self.assertIn(old, text)
            text = text.replace(old, new)
        path = os.path.join(self.scratch, "record.toon")
        write(path, text)
        self.record = (path, branch)

    def push(self, remote, marker):
        return git(self.clone, "push", remote, TASK_BRANCH, env=self.env_for(marker), check=False)

    def origin_head(self, branch=TASK_BRANCH):
        origin = os.path.join(self.scratch, "origin.git")
        return git(None, "--git-dir", origin, "rev-parse", "--verify", "-q", "refs/heads/" + branch,
                   env=self.env, check=False).stdout.strip()

    def assertOriginRefused(self, result, reason):
        self.assertNotEqual(result.returncode, 0)
        self.assertIn(reason, result.stderr)
        self.assertEqual(self.origin_head(), "")

    def test_refuses_a_branch_the_gate_never_ran(self):
        self.assertOriginRefused(self.push("origin", marker=False), "the newest gate run is missing")

    def test_refuses_another_remote(self):
        other = os.path.join(self.scratch, "other.git")
        git(None, "init", "-q", "--bare", other, env=self.env)
        git(self.clone, "remote", "add", "other", other, env=self.env)
        self.gate_ran()
        result = self.push("other", marker=False)
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("pre-push: refusing push to 'other'", result.stderr)

    def test_allows_the_gate(self):
        result = self.push("no-mistakes", marker=False)
        self.assertEqual(result.returncode, 0, result.stderr)

    # The crew push (AGENTS.md, The no-mistakes gate): a check-only gate run, then git push origin <branch>.
    CHECK_ONLY = {"1,intent,true,completed": "1,intent,true,skipped",
                  "3,review,true,completed": "3,review,true,skipped",
                  "5,test,true,completed": "5,test,true,skipped",
                  "6,document,true,completed": "6,document,true,skipped",
                  "8,push,true,completed": "8,push,true,skipped"}

    def test_allows_origin_after_a_full_gate_run_at_this_commit(self):
        self.gate_ran()
        result = self.push("origin", marker=False)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(self.origin_head(), git(self.clone, "rev-parse", "HEAD", env=self.env).stdout.strip())

    def test_allows_origin_after_a_check_only_gate_run_at_this_commit(self):
        self.gate_ran(**self.CHECK_ONLY)
        result = self.push("origin", marker=False)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(self.origin_head(), git(self.clone, "rev-parse", "HEAD", env=self.env).stdout.strip())

    def test_refuses_origin_for_a_commit_the_gate_did_not_check(self):
        self.gate_ran(**self.CHECK_ONLY)
        write(os.path.join(self.clone, "README.md"), "after the gate\n")
        git(self.clone, "commit", "-qam", "fix: after the gate", env=self.env)
        self.assertOriginRefused(self.push("origin", marker=False), "the newest gate run checked")

    # Issue #987: the hook compared the quoted head_sha with the bare commit and refused every such push.
    def test_allows_origin_when_the_gate_quotes_the_commit_it_checked(self):
        self.gate_ran(record=QUOTED_RUN, sha=QUOTED_SHA)
        result = self.push("origin", marker=False)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(self.origin_head(), git(self.clone, "rev-parse", "HEAD", env=self.env).stdout.strip())

    def test_refuses_origin_for_a_commit_the_gate_did_not_check_when_it_quotes_its_own(self):
        self.gate_ran(record=QUOTED_RUN, sha=QUOTED_SHA)
        checked = git(self.clone, "rev-parse", "HEAD", env=self.env).stdout.strip()
        write(os.path.join(self.clone, "README.md"), "after the gate\n")
        git(self.clone, "commit", "-qam", "fix: after the gate", env=self.env)
        head = git(self.clone, "rev-parse", "HEAD", env=self.env).stdout.strip()
        self.assertOriginRefused(self.push("origin", marker=False),
                                 "the newest gate run checked %s, not %s" % (checked, head))

    def test_refuses_origin_for_another_branch_s_run(self):
        self.gate_ran(branch="other", **self.CHECK_ONLY)
        self.assertOriginRefused(self.push("origin", marker=False), "the newest gate run is missing")

    def test_refuses_origin_while_the_run_still_runs(self):
        self.gate_ran(**{"  status: completed": "  status: running", **self.CHECK_ONLY})
        self.assertOriginRefused(self.push("origin", marker=False), "the newest gate run is running")

    def test_refuses_origin_after_a_failed_run(self):
        self.gate_ran(**{"outcome: passed-with-skips": "outcome: failed",
                         "7,lint,true,completed": "7,lint,true,failed"})
        self.assertOriginRefused(self.push("origin", marker=False), "the newest gate run ended failed")

    def test_refuses_origin_when_lint_was_skipped(self):
        self.gate_ran(**{"7,lint,true,completed": "7,lint,true,skipped", **self.CHECK_ONLY})
        self.assertOriginRefused(self.push("origin", marker=False), "checks not run or not passed: lint=skipped")

    def test_refuses_origin_when_a_test_gate_was_skipped(self):
        self.gate_ran(**{"4,gate.review.pr-agent-review,true,completed": "4,gate.test.unit-tests,true,skipped",
                         **self.CHECK_ONLY})
        self.assertOriginRefused(self.push("origin", marker=False),
                                 "checks not run or not passed: gate.test.unit-tests=skipped")

    def test_refuses_main_and_release_branches_even_after_a_passed_run(self):
        # The gate review's finding: main changes only through a merged pull request, and release/X.Y is
        # made on GitHub by release.py fix-branch, yet the gate can hold a passed run for either.
        for branch in ("main", "release/0.3"):
            self.gate_ran(branch=branch)
            result = git(self.clone, "push", "origin", "HEAD:refs/heads/" + branch, env=self.env_for(False), check=False)
            self.assertNotEqual(result.returncode, 0, branch)
            self.assertIn("main and release branches change only through a merged pull request", result.stderr)
            self.assertEqual(self.origin_head(branch), "")

    def test_checks_every_branch_of_one_push(self):
        # The gate review's finding: a command in the hook's loop that reads stdin would take the rest
        # of git's list of refs, and the branches after the first would go to origin unchecked.
        self.gate_ran(**self.CHECK_ONLY)
        git(self.clone, "branch", "inf/unchecked", env=self.env)
        result = git(self.clone, "push", "origin", TASK_BRANCH, "inf/unchecked", env=self.env_for(False), check=False)
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("refusing 'inf/unchecked' to origin: the newest gate run is missing", result.stderr)
        self.assertEqual(self.origin_head("inf/unchecked"), "")

    def test_refuses_deleting_a_branch_on_origin(self):
        self.gate_ran()
        self.assertEqual(self.push("origin", marker=False).returncode, 0)
        result = git(self.clone, "push", "origin", "--delete", TASK_BRANCH, env=self.env_for(False), check=False)
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("refusing to delete 'refs/heads/%s'" % TASK_BRANCH, result.stderr)
        self.assertNotEqual(self.origin_head(), "")

    def push_refs(self, remote, *refs, marker=False):
        return git(self.clone, "push", remote, *refs, env=self.env_for(marker), check=False)

    def test_allows_new_release_tags_to_origin_and_no_other_tag(self):
        # PLS-565 option B, piece 1: the upload step pushes the tags of an uploaded build, only new v* tags.
        git(self.clone, "tag", "-a", "v0.2.0-b1.1", "-m", "x", env=self.env)
        git(self.clone, "tag", "-a", "v0.2.0", "-m", "x", env=self.env)
        git(self.clone, "tag", "-a", "nightly-1", "-m", "x", env=self.env)
        origin = os.path.join(self.scratch, "origin.git")
        result = self.push_refs("origin", "refs/tags/v0.2.0-b1.1", "refs/tags/v0.2.0")
        self.assertEqual(result.returncode, 0, result.stderr)
        for refs in (("refs/tags/nightly-1",), (TASK_BRANCH,), ("refs/tags/v0.2.0-b1.1", TASK_BRANCH),
                     ("HEAD:refs/tags/v9.9.9-b1.1",), ("--delete", "refs/tags/v0.2.0")):
            result = self.push_refs("origin", *refs)
            self.assertNotEqual(result.returncode, 0, refs)
            self.assertIn("pre-push: refusing", result.stderr)
        tags = git(None, "--git-dir", origin, "tag", env=self.env).stdout.split()
        self.assertEqual(sorted(tags), ["v0.2.0", "v0.2.0-b1.1"])
        published = git(None, "--git-dir", origin, "rev-parse", "refs/tags/v0.2.0", env=self.env).stdout
        git(self.clone, "tag", "-f", "-a", "v0.2.0", "-m", "rewritten", env=self.env)
        result = self.push_refs("origin", "--force", "refs/tags/v0.2.0")
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("pre-push: refusing", result.stderr)
        self.assertEqual(git(None, "--git-dir", origin, "rev-parse", "refs/tags/v0.2.0", env=self.env).stdout, published)

    def test_refuses_a_gate_agent_tag_push_to_origin(self):
        git(self.clone, "tag", "-a", "v0.2.0-b1.1", "-m", "x", env=self.env)
        result = self.push_refs("origin", "refs/tags/v0.2.0-b1.1", marker=True)
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("gate agent", result.stderr)

    def test_refuses_a_gate_agent_even_toward_the_gate(self):
        result = self.push("no-mistakes", marker=True)
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("gate agent", result.stderr)

    def test_a_crewmate_commits_as_before(self):
        write(os.path.join(self.clone, "README.md"), "change\n")
        result = git(self.clone, "commit", "-qam", "fix: change", env=self.env, check=False)
        self.assertEqual(result.returncode, 0, result.stderr)


if __name__ == "__main__":
    unittest.main()
