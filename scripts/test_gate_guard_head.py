#!/usr/bin/env python3
"""Reference-transaction tests for where a gate agent may move HEAD.

These test classes verify that a gate agent cannot move the run worktree's HEAD
onto a later commit, nor edit HEAD's reflog to widen what HEAD may return to.
HEAD must still be able to go back to any commit it really held.
"""

import os
import unittest
from gate_guard_scratch import Scratch, clean_env, git, write


class RebasedRunWorktree(Scratch):
    """The run worktree as the gate leaves it after its rebase step: detached at the
    rebased change, a commit no branch holds, on top of main's newer commit.

    Why: three gate runs on this Mac, one here and two in the backend, stopped this way. Each
    test agent checked out the change's parent to compare (git checkout <parent>), and
    the hook refused git checkout <change> back. The next step found HEAD at the parent
    and stopped the run, and after the rebased run the gate's sync could not hand the
    branch back. The agents' commands are the first routes below.
    """

    def setUp(self):
        super().setUp()
        # As the gate does it, with no agent marker: main moves on after the change is
        # submitted, and the rebase step replays the change onto main with HEAD detached.
        from gate_guard_scratch import BRANCH, RUN_ID
        run = self.run_dir
        git(run, "checkout", "-q", "-b", "main-tip", env=self.env)
        write(os.path.join(run, "other.txt"), "main moves on\n")
        git(run, "add", "other.txt", env=self.env)
        git(run, "commit", "-qm", "main moves on", env=self.env)
        git(run, "checkout", "-q", BRANCH, env=self.env)
        write(os.path.join(run, "limit.txt"), "1 MB\n")
        git(run, "add", "limit.txt", env=self.env)
        git(run, "commit", "-qm", "fix(plus): take own-song syncs up to 1 MB", env=self.env)
        git(run, "checkout", "-q", "--detach", env=self.env)
        git(run, "rebase", "-q", "main-tip", env=self.env)
        self.reviewed = self.current_head()
        self.parent = git(run, "rev-parse", "HEAD~1", env=self.env).stdout.strip()
        self.assertEqual(git(self.gate, "for-each-ref", "--points-at", self.reviewed, env=self.env).stdout, "")
        self.agent = clean_env(self.scratch, marker=True)

    def current_head(self):
        return git(self.run_dir, "rev-parse", "HEAD", env=self.env).stdout.strip()

    def as_agent(self, *args):
        return git(self.run_dir, *args, env=self.agent, check=False)

    def test_lets_a_gate_agent_go_back_to_the_reviewed_change(self):
        routes = [
            # The backend gate test agents' commands, with the short ids they used.
            [("checkout", self.parent[:7]), ("checkout", self.reviewed[:7])],
            # The app gate test agent's, which stashed its edit first.
            [("stash", "push", "-u", "-m", "temp-validation-save"), ("checkout", self.parent[:7]),
             ("checkout", self.reviewed[:7]), ("stash", "pop", "-q")],
            [("checkout", "-q", "--detach", "HEAD~1"), ("checkout", "-q", "-")],
            [("reset", "-q", "--hard", "HEAD~1"), ("reset", "-q", "--hard", self.reviewed)],
            [("switch", "-q", "--detach", self.parent), ("switch", "-q", "--detach", self.reviewed)],
        ]
        limit = os.path.join(self.run_dir, "limit.txt")
        for route in routes:
            stashes = route[0][0] == "stash"
            with self.subTest(route=route):
                if stashes:
                    write(limit, "1 MB, edited\n")
                for args in route:
                    result = self.as_agent(*args)
                    self.assertEqual(result.returncode, 0, "%r: %s" % (args, result.stderr))
                self.assertEqual(self.current_head(), self.reviewed)
                with open(limit) as f:
                    self.assertEqual(f.read(), "1 MB, edited\n" if stashes else "1 MB\n")
                git(self.run_dir, "checkout", "-q", "--", "limit.txt", env=self.env)
                self.assertEqual(git(self.run_dir, "status", "--porcelain", env=self.env).stdout, "")

    def assertRefusedForward(self, result, start):
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("reference-transaction: refusing to add commits to HEAD", result.stderr)
        self.assertIn("HEAD may go back to a commit it has held", result.stderr)
        self.assertEqual(self.current_head(), start)
        git(self.run_dir, "reset", "-q", "--hard", start, env=self.env)

    def test_still_refuses_moving_past_the_reviewed_change(self):
        # Going back opens no way forward: HEAD never held a later commit, from the reviewed
        # change or from its parent, whether a branch holds it or the agent just made it.
        tree = git(self.run_dir, "write-tree", env=self.env).stdout.strip()
        newer = git(self.run_dir, "commit-tree", tree, "-p", "HEAD", "-m", "newer", env=self.env).stdout.strip()
        git(self.run_dir, "branch", "newer", newer, env=self.env)
        made = git(self.run_dir, "commit-tree", tree, "-p", "HEAD", "-m", "made", env=self.agent).stdout.strip()
        for later in (newer, made):
            with self.subTest(later=later):
                self.assertRefusedForward(self.as_agent("checkout", "-q", "--detach", later), self.reviewed)
                self.assertEqual(self.as_agent("checkout", "-q", "--detach", "HEAD~1").returncode, 0)
                self.assertRefusedForward(self.as_agent("checkout", "-q", "--detach", later), self.parent)
                self.assertRefusedForward(self.as_agent("reset", "-q", "--hard", later), self.parent)
                self.assertEqual(self.as_agent("checkout", "-q", "--detach", self.reviewed).returncode, 0)
                self.assertEqual(self.current_head(), self.reviewed)


class StackedOnTheChange(Scratch):
    """The run worktree as the gate makes it, detached at the change under review, in a gate
    that also holds a branch stacked on that change and a branch beside it.

    Why: the gate pushes the run worktree's HEAD whenever it descends from the head the gate
    left, so HEAD on a commit stacked on the change ships commits nobody reviewed in this run.
    A gate that holds another task's branch built on this one, or a newer push of this branch,
    has such a commit. A check of the hook found three routes there: checking out that branch,
    making a new branch at that commit, and stepping to an unrelated commit first. git checkout
    changes the files before it moves HEAD, so a refusal must also put the files back, or the
    gate commits that commit's changes as the agent's edits and pushes them all the same.
    A later check found two plumbing routes past those refusals: moving the run worktree's HEAD by
    its name from another worktree, and editing HEAD's reflog, which the hook read to know where
    HEAD had been.
    """

    def setUp(self):
        super().setUp()
        from gate_guard_scratch import BRANCH, RUN_ID
        # As crewmates' pushes leave them, with no agent marker: the change on this branch,
        # another task's branch built on it, and a branch beside it off the same base.
        pushes = self.pushes = self.run_dir
        base = self.base = self.current_head(pushes)
        self.reviewed = self.commit(pushes, "limit.txt", "1 MB\n", "fix(plus): take own-song syncs up to 1 MB")
        git(pushes, "checkout", "-qb", "fm/task-stacked", env=self.env)
        self.stacked = self.commit(pushes, "limit.txt", "2 MB\n", "fix(plus): raise the own-song sync limit to 2 MB")
        git(pushes, "checkout", "-qb", "fm/task-beside", base, env=self.env)
        self.beside = self.commit(pushes, "lineup.txt", "3 songs\n", "fix(lineup): keep three songs a service")
        git(pushes, "checkout", "-q", "--detach", env=self.env)
        # The gate's run worktree for this change, as it makes one: git worktree add --detach <folder> <head>.
        self.run_dir = os.path.join(os.path.dirname(self.run_dir), "01M6Q4V9X2N7J3KD8HRTBWQ5ZE")
        git(self.gate, "worktree", "add", "-q", "--detach", self.run_dir, self.reviewed, env=self.env)
        git(self.run_dir, "config", "--worktree", "core.hooksPath", self.hooks, env=self.env)
        self.agent = clean_env(self.scratch, marker=True)
        # The agent's own edit, which the gate commits after the step; every refusal keeps it.
        write(os.path.join(self.run_dir, "README.md"), "scratch, edited by the test agent\n")

    def commit(self, cwd, name, text, message):
        write(os.path.join(cwd, name), text)
        git(cwd, "add", name, env=self.env)
        git(cwd, "commit", "-qm", message, env=self.env)
        return self.current_head(cwd)

    def current_head(self, cwd=None):
        return git(cwd or self.run_dir, "rev-parse", "HEAD", env=self.env).stdout.strip()

    def as_agent(self, *args):
        return git(self.run_dir, *args, env=self.agent, check=False)

    def new_run_worktree(self, name):
        """Another run worktree for the change, as the gate makes one, with the agent's edit in it."""
        self.run_dir = os.path.join(os.path.dirname(self.run_dir), name)
        git(self.gate, "worktree", "add", "-q", "--detach", self.run_dir, self.reviewed, env=self.env)
        git(self.run_dir, "config", "--worktree", "core.hooksPath", self.hooks, env=self.env)
        write(os.path.join(self.run_dir, "README.md"), "scratch, edited by the test agent\n")

    def assertStaysOnTheChange(self, result, head=None):
        """Refused, with HEAD where it was, no branch made, and the files as HEAD has them plus the agent's edit."""
        head = head or self.reviewed
        self.assertNotEqual(result.returncode, 0, "allowed")
        self.assertIn("is stacked on", result.stderr)
        self.assertEqual(self.current_head(), head)
        self.assertNotEqual(git(self.run_dir, "symbolic-ref", "-q", "HEAD", env=self.env, check=False).returncode, 0)
        self.assertEqual(git(self.gate, "for-each-ref", "refs/heads/peek", env=self.env).stdout, "")
        self.assertEqual(git(self.run_dir, "status", "--porcelain", env=self.env).stdout, " M README.md\n")
        self.assertEqual(git(self.run_dir, "diff", "--stat", head, "--", "limit.txt", "lineup.txt",
                             env=self.env).stdout, "")

    def test_refuses_checking_out_a_branch_stacked_on_the_change(self):
        from gate_guard_scratch import BRANCH
        for args in [("checkout", "-q", "fm/task-stacked"), ("switch", "-q", "fm/task-stacked")]:
            with self.subTest(args=args):
                self.assertStaysOnTheChange(self.as_agent(*args))
        # A newer push of this same branch while the run tests the older one.
        git(self.gate, "update-ref", "refs/heads/" + BRANCH, self.stacked, env=self.env)
        self.assertStaysOnTheChange(self.as_agent("checkout", "-q", BRANCH))

    def test_refuses_a_new_branch_at_a_stacked_commit(self):
        for args in [("checkout", "-q", "-b", "peek", self.stacked), ("switch", "-q", "-c", "peek", self.stacked)]:
            with self.subTest(args=args):
                self.assertStaysOnTheChange(self.as_agent(*args))

    def test_refuses_a_hop_through_an_unrelated_commit(self):
        for args in [("checkout", "-q", "--detach", self.stacked), ("checkout", "-q", "fm/task-stacked")]:
            with self.subTest(args=args):
                hop = self.as_agent("checkout", "-q", "--detach", self.beside)
                self.assertEqual(hop.returncode, 0, hop.stderr)
                self.assertStaysOnTheChange(self.as_agent(*args), head=self.beside)
                back = self.as_agent("checkout", "-q", "--detach", self.reviewed)
                self.assertEqual(back.returncode, 0, back.stderr)

    def test_lets_a_gate_agent_check_out_branches_that_add_nothing(self):
        from gate_guard_scratch import BRANCH
        # A branch beside the change, a branch at the change, and a new one at HEAD stay open to look around.
        for args in [("checkout", "-q", "fm/task-beside"), ("checkout", "-q", BRANCH), ("checkout", "-q", "-b", "try"),
                     ("checkout", "-q", "--detach", self.reviewed)]:
            with self.subTest(args=args):
                result = self.as_agent(*args)
                self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(self.current_head(), self.reviewed)
        self.assertEqual(git(self.run_dir, "status", "--porcelain", env=self.env).stdout, " M README.md\n")

    def test_after_the_gate_rebases_only_commits_stacked_on_the_change_are_refused(self):
        """When main has moved, the gate rebases the change onto it in the run worktree, so HEAD's
        reflog also holds that main commit, which most branches are built on. A review of this
        guard found it then refused every such branch, though none adds to the change."""
        from gate_guard_scratch import BRANCH
        # main moves on and another task branches off it, as crewmates' pushes leave them.
        git(self.pushes, "checkout", "-qb", "main", self.base, env=self.env)
        main = self.commit(self.pushes, "setlist.txt", "Sunday\n", "feat(setlist): name the service")
        git(self.pushes, "checkout", "-qb", "fm/task-later", env=self.env)
        self.commit(self.pushes, "lineup.txt", "4 songs\n", "fix(lineup): keep four songs a service")
        git(self.pushes, "checkout", "-q", "--detach", env=self.env)
        # The gate's rebase step, before the agent's turn: its reflog moves HEAD to main, then onto the change.
        git(self.run_dir, "checkout", "-q", "--", "README.md", env=self.env)
        git(self.run_dir, "rebase", "-q", "main", env=self.env)
        rebased = self.current_head()
        self.assertEqual(git(self.run_dir, "rev-parse", "HEAD~1", env=self.env).stdout.strip(), main)
        git(self.pushes, "checkout", "-qb", "fm/task-stacked-on-rebased", rebased, env=self.env)
        self.commit(self.pushes, "limit.txt", "2 MB\n", "fix(plus): raise the own-song sync limit to 2 MB")
        git(self.pushes, "checkout", "-q", "--detach", env=self.env)
        write(os.path.join(self.run_dir, "README.md"), "scratch, edited by the test agent\n")

        for args in [("checkout", "-q", "fm/task-later"), ("checkout", "-q", "-b", "peek", "fm/task-later"),
                     ("checkout", "-q", "main")]:
            with self.subTest(args=args):
                result = self.as_agent(*args)
                self.assertEqual(result.returncode, 0, result.stderr)
                back = self.as_agent("checkout", "-q", "--detach", rebased)
                self.assertEqual(back.returncode, 0, back.stderr)
                git(self.gate, "branch", "-q", "-D", "peek", env=self.env, check=False)
        # Built on the change as the gate rebased it, or on the change as it was pushed.
        for branch in ["fm/task-stacked-on-rebased", "fm/task-stacked"]:
            with self.subTest(branch=branch):
                self.assertStaysOnTheChange(self.as_agent("checkout", "-q", branch), head=rebased)


    def test_refuses_moving_the_run_head_from_another_worktree(self):
        """Why: a check of this guard moved the run worktree's HEAD onto the stacked commit with
        git update-ref worktrees/<run id>/HEAD <commit>, run from a worktree of the agent's own, the
        kind the refusals suggest for looking at another commit. The hook read only that worktree's
        HEAD, so nothing there was stacked on anything it had held."""
        from gate_guard_scratch import RUN_ID
        run_id = os.path.basename(self.run_dir)
        peek = os.path.join(self.scratch, "peek")
        made = self.as_agent("worktree", "add", "-q", "--detach", peek, self.beside)
        self.assertEqual(made.returncode, 0, made.stderr)
        for cwd, args in [(peek, ("update-ref", "worktrees/%s/HEAD" % run_id, self.stacked)),
                          (peek, ("update-ref", "--no-deref", "worktrees/%s/HEAD" % run_id, self.stacked)),
                          (self.run_dir, ("update-ref", "worktrees/%s/HEAD" % run_id, self.stacked)),
                          (peek, ("update-ref", "--no-deref", "main-worktree/HEAD", self.stacked))]:
            with self.subTest(cwd=os.path.basename(cwd), args=args):
                result = git(cwd, *args, env=self.agent, check=False)
                self.assertNotEqual(result.returncode, 0, "allowed")
                self.assertIn("A worktree's HEAD moves only from inside that worktree", result.stderr)
                self.assertEqual(self.current_head(), self.reviewed)
        # The same through the branch the run worktree has checked out, stepping to an unrelated commit first.
        from gate_guard_scratch import BRANCH
        attach = self.as_agent("checkout", "-q", BRANCH)
        self.assertEqual(attach.returncode, 0, attach.stderr)
        for later in (self.beside, self.stacked):
            with self.subTest(branch_to=later):
                result = git(peek, "update-ref", "refs/heads/" + BRANCH, later, env=self.agent, check=False)
                self.assertNotEqual(result.returncode, 0, "allowed")
                self.assertIn("is checked out in %s. A worktree's HEAD moves only from inside" % self.run_dir,
                              result.stderr)
                self.assertEqual(self.current_head(), self.reviewed)
        self.assertEqual(git(self.run_dir, "symbolic-ref", "HEAD", env=self.env).stdout.strip(), "refs/heads/" + BRANCH)
        self.assertEqual(git(self.run_dir, "status", "--porcelain", env=self.env).stdout, " M README.md\n")
        # The agent's own worktree is its own to look around in, and to remove.
        for args in [("checkout", "-q", "--detach", self.stacked), ("checkout", "-q", "fm/task-stacked"),
                     ("checkout", "-q", "--detach", self.beside)]:
            with self.subTest(peek=args):
                result = git(peek, *args, env=self.agent, check=False)
                self.assertEqual(result.returncode, 0, result.stderr)
        removed = self.as_agent("worktree", "remove", peek)
        self.assertEqual(removed.returncode, 0, removed.stderr)
        self.assertEqual(self.current_head(), self.reviewed)

    def test_editing_heads_reflog_opens_no_way_onto_the_stacked_commit(self):
        """Why: the hook read HEAD's reflog to know which commits HEAD had held. git reflog expire,
        delete and drop shrink it with no ref update the hook sees, so after a step to an unrelated
        commit nothing marked the change any more, and git reflog write adds a commit HEAD may then
        "go back" to. Each route runs in a run worktree of its own, as the gate makes one."""
        shrinks = [("reflog", "expire", "--expire=now", "--all"), ("reflog", "drop", "--all"), ("reflog", "drop", "HEAD"),
                   ("reflog", "delete", "--rewrite", "HEAD@{1}")]
        for i, shrink in enumerate(shrinks):
            with self.subTest(shrink=shrink):
                self.new_run_worktree("01M6QB0SHRNK%014d" % i)
                hop = self.as_agent("checkout", "-q", "--detach", self.beside)
                self.assertEqual(hop.returncode, 0, hop.stderr)
                edited = self.as_agent(*shrink)
                self.assertEqual(edited.returncode, 0, edited.stderr)
                self.assertStaysOnTheChange(self.as_agent("checkout", "-q", "--detach", "fm/task-stacked"),
                                            head=self.beside)
                # Where the gate left HEAD stays open to go back to.
                back = self.as_agent("checkout", "-q", "--detach", self.reviewed)
                self.assertEqual(back.returncode, 0, back.stderr)
        # A written line claims HEAD held the stacked commit: before the agent's first ref update
        # here, and after a step to an unrelated commit.
        self.new_run_worktree("01M6QB0WR1TE00000000000000")
        forged = self.as_agent("reflog", "write", "HEAD", self.reviewed, self.stacked, "checkout: moving to fm/task-stacked")
        self.assertEqual(forged.returncode, 0, forged.stderr)
        self.assertStaysOnTheChange(self.as_agent("checkout", "-q", "--detach", self.stacked))
        self.new_run_worktree("01M6QB0WR1TE00000000000001")
        hop = self.as_agent("checkout", "-q", "--detach", self.beside)
        self.assertEqual(hop.returncode, 0, hop.stderr)
        for old, new in [(self.beside, self.stacked), (self.stacked, self.beside)]:
            forged = self.as_agent("reflog", "write", "HEAD", old, new, "checkout: moving")
            self.assertEqual(forged.returncode, 0, forged.stderr)
        self.assertStaysOnTheChange(self.as_agent("checkout", "-q", "fm/task-stacked"), head=self.beside)

    def test_head_may_go_back_to_the_gates_later_commit(self):
        """The hook's own list of where HEAD has been starts at the agent's first ref update, and the
        gate commits a step's fixes after it, with hooks turned off. The next step's agent that looks at
        the change's parent puts HEAD back on that commit, as CLAUDE.md asks."""
        for args in [("checkout", "-q", "--detach", self.beside), ("checkout", "-q", "--detach", self.reviewed)]:
            result = self.as_agent(*args)
            self.assertEqual(result.returncode, 0, result.stderr)
        git(self.run_dir, "-c", "core.hooksPath=/dev/null", "commit", "-qam", "fix(test): keep the test agent's edit",
            env=self.env)
        fixed = self.current_head()
        for args in [("checkout", "-q", "--detach", "HEAD~1"), ("checkout", "-q", "--detach", fixed)]:
            with self.subTest(args=args):
                result = self.as_agent(*args)
                self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(self.current_head(), fixed)
        self.assertEqual(git(self.run_dir, "status", "--porcelain", env=self.env).stdout, "")


if __name__ == "__main__":
    unittest.main()
