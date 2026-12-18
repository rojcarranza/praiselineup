#!/usr/bin/env python3
"""A crewmate's clone: .githooks/pre-push lets origin take a branch only once `baseline gate` passed on its tree.

Why these tests exist: `baseline gate` (lint and the tests) replaces the no-mistakes gate (the captain's
direction, AGENTS.md "Pushing"), and the hook is all that stands between a push and a tree it never
checked. A push must not depend on the no-mistakes program, which is not run. The hook also stops main,
release/* branches, deletes, other remotes and other refs. Release tags keep their own path to origin (ios/Tools/release.py upload).
Run with the other gate guard tests: python3 scripts/test-gate-guard.py
"""

import os
import unittest

from gate_guard_scratch import Scratch, clean_env, git, write, make_repo, GIT_HOOKS

# A task branch as the crew names them.
TASK_BRANCH = "inf/baseline-rollout-de50"


class CloneHooks(Scratch):
    """.githooks in a crewmate's clone: origin takes a branch with a gate record for its tree and new release tags; commits run as before."""

    def setUp(self):
        super().setUp()
        self.clone = make_repo(os.path.join(self.scratch, "clone"), self.env)
        for name in ("origin", "no-mistakes"):
            bare = os.path.join(self.scratch, name + ".git")
            git(None, "init", "-q", "--bare", bare, env=self.env)
            git(self.clone, "remote", "add", name, bare, env=self.env)
        git(self.clone, "config", "core.hooksPath", GIT_HOOKS, env=self.env)
        git(self.clone, "checkout", "-qb", TASK_BRANCH, env=self.env)

    def env_for(self, marker):
        return clean_env(self.scratch, marker)

    def push(self, remote, marker):
        return git(self.clone, "push", remote, TASK_BRANCH, env=self.env_for(marker), check=False)

    def origin_head(self, branch=TASK_BRANCH):
        origin = os.path.join(self.scratch, "origin.git")
        return git(None, "--git-dir", origin, "rev-parse", "--verify", "-q", "refs/heads/" + branch,
                   env=self.env, check=False).stdout.strip()

    def head(self):
        return git(self.clone, "rev-parse", "HEAD", env=self.env).stdout.strip()

    def gate_passed(self):
        """`baseline gate` passed on HEAD's tree: it writes a record named for the tree in the shared git folder."""
        tree = git(self.clone, "rev-parse", "HEAD^{tree}", env=self.env).stdout.strip()
        common = git(self.clone, "rev-parse", "--path-format=absolute", "--git-common-dir", env=self.env).stdout.strip()
        os.makedirs(os.path.join(common, "baseline", "gate-records"), exist_ok=True)
        write(os.path.join(common, "baseline", "gate-records", tree), "")
        return tree

    def test_refuses_a_branch_with_no_gate_record(self):
        result = self.push("origin", marker=False)
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("no baseline gate record for tree", result.stderr)
        self.assertEqual(self.origin_head(), "")

    def test_allows_a_branch_whose_tree_has_a_gate_record(self):
        self.gate_passed()
        result = self.push("origin", marker=False)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(self.origin_head(), self.head())

    def test_refuses_a_later_commit_the_gate_did_not_check(self):
        self.gate_passed()
        self.assertEqual(self.push("origin", marker=False).returncode, 0)
        write(os.path.join(self.clone, "README.md"), "after the gate\n")
        git(self.clone, "commit", "-qam", "fix: after the gate", env=self.env)
        before = self.origin_head()
        result = self.push("origin", marker=False)
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("no baseline gate record for tree", result.stderr)
        self.assertEqual(self.origin_head(), before)

    def test_allows_a_tmp_branch_with_no_gate_record(self):
        result = git(self.clone, "push", "origin", "HEAD:refs/heads/tmp/check-it", env=self.env_for(False), check=False)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(self.origin_head("tmp/check-it"), self.head())

    def test_allows_a_commit_already_on_origins_default_branch(self):
        git(self.clone, "update-ref", "refs/remotes/origin/main", "HEAD", env=self.env)
        result = self.push("origin", marker=False)
        self.assertEqual(result.returncode, 0, result.stderr)

    def test_refuses_another_remote(self):
        other = os.path.join(self.scratch, "other.git")
        git(None, "init", "-q", "--bare", other, env=self.env)
        git(self.clone, "remote", "add", "other", other, env=self.env)
        result = self.push("other", marker=False)
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("pre-push: refusing push to 'other'", result.stderr)

    def test_allows_the_gate(self):
        result = self.push("no-mistakes", marker=False)
        self.assertEqual(result.returncode, 0, result.stderr)

    def test_refuses_main_and_release_branches(self):
        # main changes only through a merged pull request, and release/X.Y is made on GitHub by release.py fix-branch.
        for branch in ("main", "release/0.3"):
            result = git(self.clone, "push", "origin", "HEAD:refs/heads/" + branch, env=self.env_for(False), check=False)
            self.assertNotEqual(result.returncode, 0, branch)
            self.assertIn("main and release branches change only through a merged pull request", result.stderr)
            self.assertEqual(self.origin_head(branch), "")

    def test_checks_every_ref_of_one_push(self):
        # A command in the hook's loop that reads stdin would take the rest of git's list of refs,
        # and the refs after the first would go to origin unchecked.
        self.gate_passed()
        result = git(self.clone, "push", "origin", TASK_BRANCH, "HEAD:refs/heads/main", env=self.env_for(False), check=False)
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("refusing 'refs/heads/main' to origin", result.stderr)
        self.assertEqual(self.origin_head("main"), "")

    def test_refuses_deleting_a_branch_on_origin(self):
        self.gate_passed()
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
        for refs in (("refs/tags/nightly-1",), ("HEAD:refs/tags/v9.9.9-b1.1",), ("--delete", "refs/tags/v0.2.0")):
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
