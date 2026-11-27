#!/usr/bin/env python3
"""The gate refuses a push that names no issue for its pull request to close.

Why these tests exist: the gate writes each pull request's description, and it puts every issue
reference in the text it writes itself in code formatting, where GitHub does not read it. PR #629
named its issue only in its intent, so the gate published "Closes `#624`": the pull request linked
no issue and merged with #624 still open (issue #631). The gate links an issue only from the push
option no-mistakes.closes=<n>, which no-mistakes axi run --closes <n> sends, so .githooks/pre-receive,
installed in the gate's hooks folder as pre-receive.no-mistakes-user, refuses a push that would
open or update a pull request without one.

A crewmate's clone pushes to the scratch gate as git push no-mistakes does. Run with the other
gate guard tests: python3 scripts/test-gate-guard.py
"""

import os
import unittest

from gate_guard_scratch import GATE_PRE_RECEIVE, Scratch, git, write, make_repo

# A task branch as the crew names them.
TASK_BRANCH = "inf/gate-plain-issue-links-44e5"


class IssueLinks(Scratch):
    """.githooks/pre-receive, run by the gate's own pre-receive hook for a push to the gate."""

    def setUp(self):
        super().setUp()
        self.clone = make_repo(os.path.join(self.scratch, "clone"), self.env)
        git(self.clone, "remote", "add", "no-mistakes", self.gate, env=self.env)
        git(self.clone, "checkout", "-qb", TASK_BRANCH, env=self.env)
        self.head = self.commit("fix: link the issue")

    def commit(self, message):
        write(os.path.join(self.clone, "README.md"), message + "\n")
        git(self.clone, "commit", "-qam", message, env=self.env)
        return git(self.clone, "rev-parse", "HEAD", env=self.env).stdout.strip()

    def gate_head(self):
        found = git(self.gate, "rev-parse", "-q", "--verify", "refs/heads/" + TASK_BRANCH, env=self.env, check=False)
        return found.stdout.strip() or None

    def push(self, *args):
        return git(self.clone, "push", *args, env=self.env, check=False)

    def assertRefused(self, result, gate_head):
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("refusing the push of %s: it names no issue for its pull request to close" % TASK_BRANCH,
                      result.stderr)
        self.assertIn("no-mistakes axi run --intent-file <file> --skip pr", result.stderr)
        self.assertEqual(self.gate_head(), gate_head)

    def test_refuses_a_push_that_names_no_issue(self):
        # How #629's branch reached the gate: a plain push, with its issue named only in the intent.
        self.assertRefused(self.push("no-mistakes", TASK_BRANCH), None)
        self.assertRefused(self.push("-o", "no-mistakes.closes=", "no-mistakes", TASK_BRANCH), None)

    def test_takes_a_push_that_names_its_issues(self):
        result = self.push("-o", "no-mistakes.closes=631", "no-mistakes", TASK_BRANCH)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(self.gate_head(), self.head)
        # A later push of the branch starts a run that rewrites the pull request's description,
        # which then keeps an issue only if this push names it too.
        fixed = self.commit("fix: answer the review")
        self.assertRefused(self.push("no-mistakes", TASK_BRANCH), self.head)
        # #618 closed three issues, one option each.
        result = self.push("-o", "no-mistakes.closes=598", "-o", "no-mistakes.closes=613",
                           "-o", "no-mistakes.closes=614", "no-mistakes", TASK_BRANCH)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(self.gate_head(), fixed)

    def test_takes_a_push_that_skips_the_pr_step(self):
        # The crew pushes with no-mistakes axi run --skip pr and writes Closes #<n> in its own
        # pull request's text, so the gate opens none (and axi run refuses --closes beside it).
        result = self.push("-o", "no-mistakes.skip=pr", "no-mistakes", TASK_BRANCH)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(self.gate_head(), self.head)
        fixed = self.commit("fix: answer the review")
        result = self.push("-o", "no-mistakes.skip=pr,document", "no-mistakes", TASK_BRANCH)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(self.gate_head(), fixed)

    def test_still_refuses_a_push_that_skips_only_other_steps(self):
        self.assertRefused(self.push("-o", "no-mistakes.skip=lint", "no-mistakes", TASK_BRANCH), None)
        self.assertRefused(self.push("-o", "no-mistakes.skip=pr-agent-review", "no-mistakes", TASK_BRANCH), None)

    def test_refuses_a_push_whose_refs_never_reach_the_check(self):
        # The gate's own pre-receive asks its daemon to admit the push before it runs this check. If
        # that step ever read the refs git hands the hook, the check would read none and, without
        # this refusal, let every push through unchecked, an issue named or not.
        write(os.path.join(self.hooks, "pre-receive"),
              GATE_PRE_RECEIVE.replace('USER_HOOK=', 'cat >/dev/null\nUSER_HOOK=', 1))
        result = self.push("-o", "no-mistakes.closes=631", "no-mistakes", TASK_BRANCH)
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("no refs reached the issue check", result.stderr)
        self.assertIsNone(self.gate_head())

    def test_lets_a_branch_be_deleted(self):
        # Deleting a branch from the gate starts no run and opens no pull request.
        self.assertEqual(self.push("-o", "no-mistakes.closes=631", "no-mistakes", TASK_BRANCH).returncode, 0)
        result = self.push("no-mistakes", "--delete", TASK_BRANCH)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertIsNone(self.gate_head())


if __name__ == "__main__":
    unittest.main()
