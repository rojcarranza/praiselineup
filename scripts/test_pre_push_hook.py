#!/usr/bin/env python3
"""A crewmate's clone: what .githooks/pre-push lets through to origin.

Why these tests exist: the hook stops a push to main or a release/* branch, a delete, another remote and another ref, which change only
through a merged pull request or release.py. Release tags keep their own path
to origin (ios/Tools/release.py upload).
Run with: python3 scripts/test_pre_push_hook.py
"""

import itertools
import os
import shutil
import subprocess
import tempfile
import unittest

REPO = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
GIT_HOOKS = os.path.join(REPO, ".githooks")


def clean_env():
    """The environment of a process the test starts: no ambient git state."""
    env = {k: v for k, v in os.environ.items() if not k.startswith("GIT_")}
    env.update({
        "GIT_CONFIG_GLOBAL": os.devnull,
        "GIT_CONFIG_NOSYSTEM": "1",
        "GIT_AUTHOR_NAME": "Test", "GIT_AUTHOR_EMAIL": "test@example.com",
        "GIT_COMMITTER_NAME": "Test", "GIT_COMMITTER_EMAIL": "test@example.com",
    })
    return env


def git(cwd, *args, env, check=True):
    return subprocess.run(["git", *args], cwd=cwd, env=env, capture_output=True, text=True, check=check, timeout=60)


def write(path, text):
    with open(path, "w") as f:
        f.write(text)


def make_repo(path, env):
    git(None, "init", "-q", "-b", "main", path, env=env)
    write(os.path.join(path, "README.md"), "scratch\n")
    git(path, "add", "README.md", env=env)
    git(path, "commit", "-qm", "first", env=env)
    return path


class Scratch(unittest.TestCase):
    """A scratch folder, removed after each test, and the clean environment to run git in."""

    def setUp(self):
        self.scratch = os.path.realpath(tempfile.mkdtemp(prefix="push-hook-"))
        self.addCleanup(shutil.rmtree, self.scratch, True)
        self.env = clean_env()


# A task branch as the crew names them.
TASK_BRANCH = "inf/remove-baseline-from-praiselineup-2ade"


class CloneHooks(Scratch):
    """.githooks in a crewmate's clone: origin takes a task branch and new release tags; commits run as before."""

    def setUp(self):
        super().setUp()
        self.clone = make_repo(os.path.join(self.scratch, "clone"), self.env)
        bare = os.path.join(self.scratch, "origin.git")
        git(None, "init", "-q", "--bare", bare, env=self.env)
        git(self.clone, "remote", "add", "origin", bare, env=self.env)
        git(self.clone, "config", "core.hooksPath", GIT_HOOKS, env=self.env)
        git(self.clone, "checkout", "-qb", TASK_BRANCH, env=self.env)

    def push(self, remote):
        return git(self.clone, "push", remote, TASK_BRANCH, env=self.env, check=False)

    def origin_head(self, branch=TASK_BRANCH):
        origin = os.path.join(self.scratch, "origin.git")
        return git(None, "--git-dir", origin, "rev-parse", "--verify", "-q", "refs/heads/" + branch,
                   env=self.env, check=False).stdout.strip()

    def head(self):
        return git(self.clone, "rev-parse", "HEAD", env=self.env).stdout.strip()

    def test_allows_a_task_branch(self):
        result = self.push("origin")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(self.origin_head(), self.head())

    def test_refuses_another_remote(self):
        other = os.path.join(self.scratch, "other.git")
        git(None, "init", "-q", "--bare", other, env=self.env)
        git(self.clone, "remote", "add", "other", other, env=self.env)
        result = self.push("other")
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("pre-push: refusing push to 'other'", result.stderr)

    def test_refuses_main_and_release_branches(self):
        # main changes only through a merged pull request, and release/X.Y is made on GitHub by release.py fix-branch.
        for branch in ("main", "release/0.3"):
            result = git(self.clone, "push", "origin", "HEAD:refs/heads/" + branch, env=self.env, check=False)
            self.assertNotEqual(result.returncode, 0, branch)
            self.assertIn("main and release branches change only through a merged pull request", result.stderr)
            self.assertEqual(self.origin_head(branch), "")

    def test_checks_every_ref_of_one_push(self):
        # A command in the hook's loop that reads stdin would take the rest of git's list of refs,
        # and the refs after the first would go to origin unchecked.
        result = git(self.clone, "push", "origin", TASK_BRANCH, "HEAD:refs/heads/main", env=self.env, check=False)
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("refusing 'refs/heads/main' to origin", result.stderr)
        self.assertEqual(self.origin_head("main"), "")

    def test_refuses_deleting_a_branch_on_origin(self):
        self.assertEqual(self.push("origin").returncode, 0)
        result = git(self.clone, "push", "origin", "--delete", TASK_BRANCH, env=self.env, check=False)
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("refusing to delete 'refs/heads/%s'" % TASK_BRANCH, result.stderr)
        self.assertNotEqual(self.origin_head(), "")

    def push_refs(self, remote, *refs):
        return git(self.clone, "push", remote, *refs, env=self.env, check=False)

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

    def test_a_crewmate_commits_as_before(self):
        write(os.path.join(self.clone, "README.md"), "change\n")
        result = git(self.clone, "commit", "-qam", "fix: change", env=self.env, check=False)
        self.assertEqual(result.returncode, 0, result.stderr)


# Ref names a push can carry, the near misses of main and release/* among them.
REMOTE_REFS = ("refs/heads/main", "refs/heads/release/0.3", "refs/heads/release/a/b", "refs/heads/maint", "refs/heads/release-1",
               "refs/heads/inf/main", "refs/heads/tmp/check-it", "refs/heads/" + TASK_BRANCH,
               "refs/tags/v0.2.0", "refs/tags/nightly-1", "refs/notes/commits")
SHA, ZERO, ZERO256 = "1" * 40, "0" * 40, "0" * 64


def may_go(local_ref, local_sha, remote_ref, remote_sha):
    """The rule: never a delete; a v* tag only when new and from a local v* tag; a branch only when not main or release/*."""
    if local_sha in (ZERO, ZERO256):
        return False
    if remote_ref.startswith("refs/tags/v"):
        return local_ref.startswith("refs/tags/v") and remote_sha in (ZERO, ZERO256)
    if not remote_ref.startswith("refs/heads/"):
        return False
    name = remote_ref[len("refs/heads/"):]
    return name != "main" and not name.startswith("release/")


class EveryPush(unittest.TestCase):
    """The hook run on every push of one or two refs built from the names above (the owner keeps main and release/* behind pull requests)."""

    def hook(self, remote, refs):
        lines = "".join(" ".join(ref) + "\n" for ref in refs)
        return subprocess.run(["sh", os.path.join(GIT_HOOKS, "pre-push"), remote, "url"], input=lines, capture_output=True, text=True,
                              timeout=60).returncode

    def refs(self, shas):
        return list(itertools.product(("refs/tags/v0.2.0", "HEAD"), shas, REMOTE_REFS, shas))

    def test_one_ref(self):
        for ref in self.refs((SHA, ZERO, ZERO256)):
            for remote in ("origin", "other"):
                self.assertEqual(self.hook(remote, [ref]) == 0, remote == "origin" and may_go(*ref), (remote, ref))

    def test_two_refs_go_only_when_both_may(self):
        for pair in itertools.product(self.refs((SHA, ZERO)), repeat=2):
            self.assertEqual(self.hook("origin", pair) == 0, may_go(*pair[0]) and may_go(*pair[1]), pair)

    def test_a_push_naming_no_ref_is_refused(self):
        self.assertNotEqual(self.hook("origin", []), 0)


if __name__ == "__main__":
    unittest.main()
