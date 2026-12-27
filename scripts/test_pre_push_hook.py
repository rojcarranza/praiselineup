#!/usr/bin/env python3
"""A crewmate's clone: what .githooks/pre-push lets through to origin.

Why these tests exist: the hook stops a push to main or a release/* branch, a delete, another remote and another ref, which change only
through a merged pull request or release.py. Release tags keep their own path
to origin (ios/Tools/release.py upload). PraiseLineup joins the new-project stages, and a private repository of a free account cannot
require a check, so the hook runs the stage and proof checks on each pushed branch once the project has them.
Those checks can outlast the time GitHub holds a silent connection, so a clone's set-up has ssh keep it alive.
Run with: python3 scripts/test_pre_push_hook.py
"""

import itertools
import os
import re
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


class Clone(Scratch):
    """A crewmate's clone with a bare origin and the project's hooks."""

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

    def push_refs(self, remote, *refs):
        return git(self.clone, "push", remote, *refs, env=self.env, check=False)


class CloneHooks(Clone):
    """.githooks in a crewmate's clone: origin takes a task branch and new release tags; commits run as before."""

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


# A push whose hook took 330 s reached GitHub over a silent connection and one that took 420 s did not (measured 28 December 2026).
GITHUB_HELD_A_SILENT_PUSH = 330


class SetUpClone(Clone):
    """scripts/set-up-clone.sh, run once in a new clone, is all a push over ssh needs.

    Intent (issue #1569, three pushes lost on 27 December 2026): a push whose hook runs its proofs for ten minutes still reaches
    GitHub, with nothing for the pusher to set by hand. The connection is git's own: a stand-in named ssh takes the command
    line git gives it and runs git's receiving end here, and the real ssh says what that command line means.
    """

    def setUp(self):
        super().setUp()
        git(self.clone, "config", "--unset", "core.hooksPath", env=self.env)
        git(self.clone, "remote", "set-url", "origin", "git@github.com:origin.git", env=self.env)
        for path in ("scripts/set-up-clone.sh", ".githooks/pre-push"):
            os.makedirs(os.path.dirname(os.path.join(self.clone, path)), exist_ok=True)
            shutil.copy(os.path.join(REPO, path), os.path.join(self.clone, path))
        programs = os.path.join(self.scratch, "programs")
        os.mkdir(programs)
        self.asked = os.path.join(self.scratch, "ssh-arguments")
        write(os.path.join(programs, "ssh"),
              '#!/bin/sh\nprintf "%%s\\n" "$@" >"%s"\nfor command; do :; done\ncd "%s" && eval "$command"\n' % (self.asked, self.scratch))
        os.chmod(os.path.join(programs, "ssh"), 0o755)
        self.env["PATH"] = programs + os.pathsep + self.env["PATH"]

    def set_up(self):
        subprocess.run(["sh", os.path.join(self.clone, "scripts", "set-up-clone.sh")], cwd=self.scratch, env=self.env,
                       capture_output=True, text=True, check=True, timeout=60)

    def ssh_settings(self):
        """What OpenSSH makes of the last push's command line, away from this person's own ssh settings."""
        with open(self.asked) as f:
            options = f.read().splitlines()[:-1]
        shown = subprocess.run(["/usr/bin/ssh", "-G", "-F", os.devnull, *options], capture_output=True, text=True, check=True, timeout=60)
        return dict(line.split(" ", 1) for line in shown.stdout.splitlines() if " " in line)

    def test_a_push_keeps_its_waiting_connection_alive(self):
        self.set_up()
        result = self.push("origin")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(self.origin_head(), self.head())
        self.assertIn(int(self.ssh_settings()["serveraliveinterval"]), range(1, GITHUB_HELD_A_SILENT_PUSH // 2))

    def test_it_turns_the_push_hook_on(self):
        self.set_up()
        result = self.push_refs("origin", "HEAD:refs/heads/main")
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("main and release branches change only through a merged pull request", result.stderr)

    def test_it_keeps_the_ssh_command_a_person_already_has(self):
        # Their key is what lets the push in; run twice, since a person may not remember the first time.
        key = os.path.join(self.scratch, "work-key")
        write(key, "")
        git(self.clone, "config", "core.sshCommand", "ssh -i " + key, env=self.env)
        self.set_up()
        once = git(self.clone, "config", "core.sshCommand", env=self.env).stdout
        self.set_up()
        self.assertEqual(git(self.clone, "config", "core.sshCommand", env=self.env).stdout, once)
        self.assertEqual(self.push("origin").returncode, 0)
        settings = self.ssh_settings()
        self.assertEqual(settings["identityfile"], key)
        self.assertIn(int(settings["serveraliveinterval"]), range(1, GITHUB_HELD_A_SILENT_PUSH // 2))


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


class EveryPush(Scratch):
    """The hook run on every push of one or two refs built from the names above (the owner keeps main and release/* behind pull requests)."""

    def setUp(self):
        # Away from this clone, so that no check the project holds runs on the made-up commits.
        super().setUp()
        self.repo = make_repo(os.path.join(self.scratch, "repo"), self.env)

    def hook(self, remote, refs):
        lines = "".join(" ".join(ref) + "\n" for ref in refs)
        return subprocess.run(["sh", os.path.join(GIT_HOOKS, "pre-push"), remote, "url"], input=lines, cwd=self.repo, env=self.env,
                              capture_output=True, text=True, timeout=60).returncode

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


# What a commit's copy of the two checks does; "none" is a commit without them.
CHECKS = {"pass": (0, 0), "stage-refuses": (1, 0), "stage-cannot-judge": (2, 0), "proof-refuses": (0, 1)}


class CheckedPushes(Clone):
    """Once the project has the checks, a branch reaches origin only when they pass on its newest commit."""

    def put_checks(self, kind):
        # Stand-ins for the two scripts of the new-project skill: the hook is what is under test, and it reads only their exits.
        folder = os.path.join(self.clone, "scripts")
        if kind == "none":
            git(self.clone, "rm", "-rq", "--ignore-unmatch", "scripts", env=self.env)
            return
        os.makedirs(folder, exist_ok=True)
        stage, proof = CHECKS[kind]
        # It refuses to judge any other commit or files than the ones the test says were pushed.
        write(os.path.join(folder, "plan-first.sh"),
              '[ "$1 $2" = "guard ${JUDGED_AGAINST:-origin/main}" ] || exit 2\n'
              '[ -z "$PUSHED" ] || { [ "$(git rev-parse HEAD)" = "$PUSHED" ] && [ "$(cat content)" = pushed ]; } || exit 2\n'
              'exit %d\n' % stage)
        write(os.path.join(folder, "proofs.sh"), "exit %d\n" % proof)
        git(self.clone, "add", "scripts", env=self.env)

    def commit(self, message):
        git(self.clone, "commit", "-qm", message, "--allow-empty", env=self.env)
        return self.head()

    def on_main(self, kind):
        git(self.clone, "checkout", "-qB", "main", env=self.env)
        self.put_checks(kind)
        sha = self.commit("main")
        git(self.clone, "update-ref", "refs/remotes/origin/main", sha, env=self.env)
        git(self.clone, "checkout", "-qB", TASK_BRANCH, env=self.env)

    def test_every_mix_of_the_checks_on_main_and_on_the_branch(self):
        for on_main, on_branch in itertools.product(("none", *CHECKS), repeat=2):
            with self.subTest(on_main=on_main, on_branch=on_branch):
                self.setUp()
                self.on_main(on_main)
                self.put_checks(on_branch)
                self.commit("change")
                judge = on_branch if on_main == "none" else on_main
                result = self.push("origin")
                self.assertEqual(result.returncode == 0, judge in ("none", "pass"), result.stderr)
                self.assertEqual(self.origin_head() != "", judge in ("none", "pass"))

    def test_one_refused_commit_holds_the_whole_push(self):
        self.on_main("none")
        self.put_checks("pass")
        self.commit("fine")
        git(self.clone, "checkout", "-qb", "inf/second", env=self.env)
        self.put_checks("stage-refuses")
        self.commit("refused")
        result = self.push_refs("origin", TASK_BRANCH, "inf/second")
        self.assertNotEqual(result.returncode, 0)
        self.assertEqual(self.origin_head(), "")

    def test_an_uncommitted_edit_does_not_pass_a_push(self):
        self.on_main("none")
        self.put_checks("proof-refuses")
        self.commit("change")
        write(os.path.join(self.clone, "scripts", "proofs.sh"), "exit 0\n")
        self.assertNotEqual(self.push("origin").returncode, 0)

    def test_judges_the_pushed_commit_from_a_linked_worktree(self):
        # A crewmate pushes from a linked worktree, where Git points GIT_DIR at it while the hook runs.
        self.on_main("none")
        self.put_checks("pass")
        write(os.path.join(self.clone, "content"), "pushed\n")
        git(self.clone, "add", "content", env=self.env)
        pushed = self.commit("change")
        git(self.clone, "checkout", "-q", "main", env=self.env)
        linked = os.path.join(self.scratch, "linked")
        git(self.clone, "worktree", "add", "-q", "-b", "inf/other", linked, env=self.env)
        write(os.path.join(linked, "content"), "uncommitted\n")
        result = git(linked, "push", "origin", TASK_BRANCH, env={**self.env, "PUSHED": pushed}, check=False)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(self.origin_head(), pushed)

    def released(self, kind):
        """A release branch cut at an older main commit, a later main with these checks, and a fix cut from the release."""
        self.on_main("none")
        release = self.head()
        git(self.clone, "update-ref", "refs/remotes/origin/release/0.3", release, env=self.env)
        self.on_main(kind)
        git(self.clone, "checkout", "-qB", TASK_BRANCH, release, env=self.env)
        self.commit("fix")

    def test_a_release_fix_goes_while_its_release_holds_no_checks(self):
        # docs/RELEASING.md, "A fix to a released build", step 3: a release older than the checks holds no plan to judge by.
        self.released("stage-refuses")
        result = self.push("origin")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(self.origin_head(), self.head())

    def test_a_release_fix_is_judged_against_a_release_that_holds_checks(self):
        for kind, another_fix_merged in itertools.product(("pass", "stage-refuses", "proof-refuses"), (False, True)):
            with self.subTest(release=kind, another_fix_merged=another_fix_merged):
                self.setUp()
                self.on_main(kind)
                git(self.clone, "update-ref", "refs/remotes/origin/release/0.4", self.head(), env=self.env)
                self.on_main("pass")
                git(self.clone, "checkout", "-qB", TASK_BRANCH, "origin/release/0.4", env=self.env)
                self.commit("fix")
                if another_fix_merged:
                    git(self.clone, "checkout", "-qB", "inf/first-fix", "origin/release/0.4", env=self.env)
                    git(self.clone, "update-ref", "refs/remotes/origin/release/0.4", self.commit("first fix"), env=self.env)
                    git(self.clone, "checkout", "-q", TASK_BRANCH, env=self.env)
                self.env["JUDGED_AGAINST"] = "origin/release/0.4"
                result = self.push("origin")
                self.assertEqual(result.returncode == 0, kind == "pass", result.stderr)

    def test_a_branch_with_newer_main_than_a_release_is_judged_against_main(self):
        for kind in ("pass", "stage-refuses"):
            with self.subTest(main=kind):
                self.setUp()
                self.on_main("none")
                git(self.clone, "update-ref", "refs/remotes/origin/release/0.3", self.head(), env=self.env)
                self.on_main(kind)
                self.commit("change")
                result = self.push("origin")
                self.assertEqual(result.returncode == 0, kind == "pass", result.stderr)

    def test_a_commit_already_on_main_is_not_checked_again(self):
        self.on_main("stage-refuses")
        result = self.push("origin")
        self.assertEqual(result.returncode, 0, result.stderr)

    def test_release_tags_are_not_checked(self):
        self.on_main("stage-refuses")
        self.commit("change")
        git(self.clone, "tag", "-a", "v0.2.0", "-m", "x", env=self.env)
        result = self.push_refs("origin", "refs/tags/v0.2.0")
        self.assertEqual(result.returncode, 0, result.stderr)


# Git's own ways to write a committed file as other text than the commit holds. A plan committed as UTF-8 and checked out
# as one of these is a file the checks read no rule and no piece in.
CONVERSIONS = ("working-tree-encoding=UTF-16", "working-tree-encoding=UTF-32")


class PlanOfThePushedCommit(Clone):
    """Intent: PraiseLineup keeps the new-project skill's proof check, which reads the plan from the judged commit.

    Rule: a push is refused when its commit marks a piece done with no proof, whatever a committed attribute has Git write
    in the planning documents. Bounded check: each of CONVERSIONS, set in the root folder and in docs/. The documents and
    both checks are this project's own, the documents cut to rule R1 and its piece.
    """

    def put(self, path, text):
        os.makedirs(os.path.dirname(os.path.join(self.clone, path)), exist_ok=True)
        write(os.path.join(self.clone, path), text)

    def commit_all(self, message):
        git(self.clone, "add", "-A", env=self.env)
        git(self.clone, "commit", "-qm", message, env=self.env)

    def project(self, path):
        with open(os.path.join(REPO, path)) as f:
            return f.read()

    def test_a_garbled_plan_does_not_hide_a_missing_proof(self):
        plan = "docs/BUILD-PLAN.md"
        design = re.sub(r"(?m)^\| R(?!1 )\d+ \|.*\n", "", self.project("docs/ARCHITECTURE.md"))
        pieces = re.sub(r"(?m)^\| \[.\] \| (?![12] )\d+ \|.*\n", "", self.project(plan))
        done, unfinished = (re.sub(r"(?m)^\| \[.\] \| 2 \|", "| [%s] | 2 |" % mark, pieces) for mark in "x ")
        git(self.clone, "checkout", "-qB", "main", env=self.env)
        # The stage check refuses a Covers path that matches no file, so each path R1 names is here, empty.
        for path in re.findall(r"`(ios/[^`]+)`", re.search(r"(?m)^\| R1 \|.*", design).group()):
            self.put(path + ("stand-in.swift" if path.endswith("/") else ""), "")
        for path in ("VISION.md", "docs/PRD.md", "scripts/plan-first.sh", "scripts/proofs.sh"):
            self.put(path, self.project(path))
        self.put("docs/ARCHITECTURE.md", design)
        self.put(plan, unfinished)
        self.commit_all("plan")
        git(self.clone, "update-ref", "refs/remotes/origin/main", self.head(), env=self.env)
        for number, (conversion, folder) in enumerate(itertools.product(CONVERSIONS, ("", "docs/"))):
            with self.subTest(conversion=conversion, attributes=folder + ".gitattributes"):
                branch = "inf/garbled-%d" % number
                git(self.clone, "checkout", "-qfB", branch, "main", env=self.env)
                self.put(plan, done)
                self.commit_all("piece 2")
                # Committed on its own, or "git add" would convert the documents too.
                self.put(folder + ".gitattributes", "*.md %s\n" % conversion)
                git(self.clone, "add", folder + ".gitattributes", env=self.env)
                git(self.clone, "commit", "-qm", "attributes", env=self.env)
                result = self.push_refs("origin", branch)
                self.assertNotEqual(result.returncode, 0, result.stderr)
                self.assertIn("proofs/tla/R1.cfg is missing, and piece 2 is marked done", result.stderr)
                self.assertEqual(self.origin_head(branch), "")


if __name__ == "__main__":
    unittest.main()
