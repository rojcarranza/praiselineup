#!/usr/bin/env python3
"""Tests that a nightly run removes the checkouts an earlier, killed run left in the nightly folder.

Intent (issue #1103): a run killed before its cleanup ran, by launchd's SIGKILL after the job's exit timeout or a power loss, left
its two checkouts in the nightly folder, src-<stamp> of the app and backend-<stamp> of the backend, registered as worktrees of the
clones they came from. The next run deleted only that run's derived data and simulator clones, so on 7 December 2026 one Mac's nightly
folder held three backend checkouts of 2.6 GB each and their three app checkouts, from runs killed on 29 November and 6 December, and
another's a backend checkout of 803 MB from 24 November that its clone no longer listed. So a run removes every checkout an earlier run
left, and its registration in its clone, in each state a kill leaves one: registered; locked, as `git worktree add` leaves one it was
still checking out; or no longer known to its clone, as `git worktree remove` leaves one it could not delete while a process still
wrote into it.

Everything runs in a scratch nightly folder with scratch clones and stand-ins (test_nightly_stop.ScratchCheckouts).
Run with: python3 ios/Tools/test_nightly_checkouts.py
"""

import os
import shutil
import signal
import unittest

from test_nightly_stop import APP_TSAN, ScratchCheckouts, wait_for_mark

# The tested commit's app Thread Sanitizer script, which with PL_HANG set works until something stops it.
TSAN_HANGS = APP_TSAN.replace("#!/bin/sh\n", '#!/bin/sh\necho "tsan started" >> "$PL_MARKS"\n[ -n "${PL_HANG:-}" ] && sleep 60\n', 1)


class KilledRunsCheckouts(ScratchCheckouts):
    only = "tsan"
    app_files = {"ios/Tools/tsan_unit_tests.sh": TSAN_HANGS}

    def checkouts(self):
        return sorted(n for n in os.listdir(self.home) if n.startswith(("src-", "backend-")))

    def registered(self, clone):
        """The clone's worktrees other than the clone itself."""
        listed = self.git(clone, "worktree", "list", "--porcelain").splitlines()
        return [line.split(" ", 1)[1] for line in listed if line.startswith("worktree ")][1:]

    def leftover(self, clone, name):
        """A checkout of the clone's main in the nightly folder, made as a run makes its own."""
        path = os.path.join(self.home, name)
        os.makedirs(self.home, exist_ok=True)
        self.git(clone, "worktree", "add", "--detach", "--quiet", path, "main")
        return path

    def assert_the_next_run_removes_them(self):
        status, out = self.finish(self.start(self.env))
        self.assertEqual(status, 0, out)
        self.assertEqual(self.checkouts(), [], "a checkout of an earlier run is still in the nightly folder")
        for clone in (self.app, self.backend):
            self.assertEqual(self.registered(clone), [], f"a checkout of an earlier run is still registered in {clone}")

    def test_the_next_run_removes_the_checkouts_of_a_run_killed_mid_stage(self):
        killed = self.start(dict(self.env, PL_HANG="1"))
        wait_for_mark(self, self.marks, "tsan started", killed)
        os.killpg(killed.pid, signal.SIGKILL)    # as launchd ends a job still running at the end of its exit timeout
        killed.communicate()
        self.assertEqual([n.split("-")[0] for n in self.checkouts()], ["backend", "src"], "the kill left no checkouts to remove")
        self.assertEqual([len(self.registered(c)) for c in (self.app, self.backend)], [1, 1])
        self.assert_the_next_run_removes_them()

    def test_a_checkout_git_left_locked_is_removed(self):
        # git worktree add locks the checkout with this reason until its checkout ends, so a kill during the checkout leaves it locked.
        path = self.leftover(self.backend, "backend-2026-12-06-140825")
        self.git(self.backend, "worktree", "lock", "--reason", "initializing", path)
        self.assert_the_next_run_removes_them()

    def test_a_checkout_its_clone_no_longer_knows_is_removed(self):
        name = "backend-2026-11-24-071316"
        self.leftover(self.backend, name)
        shutil.rmtree(os.path.join(self.backend, ".git", "worktrees", name))
        self.assert_the_next_run_removes_them()


if __name__ == "__main__":
    unittest.main()
