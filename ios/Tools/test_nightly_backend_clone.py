#!/usr/bin/env python3
"""Tests that a --here nightly run stops when the backend clone is behind its origin (PLS-1219); see HereRunChecksTheBackendClone.

Run with: python3 ios/Tools/test_nightly_backend_clone.py
"""

import os
import subprocess
import unittest

from test_nightly_stop import ScratchCheckouts, write


class HereRunChecksTheBackendClone(ScratchCheckouts):
    """Intent (PLS-1219: a --here run tests the backend clone as it is, and a clone behind its origin lacked the licensed catalog's routes,
    so the app's catalog test failed for the clone, not the app): a --here run of a stage that uses the backend stops, naming the clone,
    when the clone is behind its origin/main; PL_ALLOW_STALE_BACKEND=1 tests it anyway, and a stage that never uses the backend runs."""
    only = "tsan"

    def here(self, **env):
        proc = subprocess.run(["/bin/sh", os.path.join(self.app, "ios/Tools/nightly_ui_tests.sh"), "--here", "--only", "tsan", "--no-post"],
                              env=dict(self.env, **env), capture_output=True, text=True, timeout=240)
        return proc.returncode, proc.stdout + proc.stderr

    def advance_backend_origin(self):
        other = os.path.join(self.tmp.name, "backend-other")
        self.git(self.tmp.name, "clone", "--quiet", os.path.join(self.tmp.name, "backend-origin.git"), other)
        write(os.path.join(other, "NEW.txt"), "new\n")
        self.git(other, "add", "-A")
        self.git(other, "commit", "--quiet", "-m", "a newer backend main")
        self.git(other, "push", "--quiet", "origin", "main")

    def test_a_clone_behind_its_origin_stops_the_run(self):
        self.advance_backend_origin()
        status, out = self.here()
        self.assertNotEqual(status, 0, out)
        self.assertIn("is 1 commits behind its origin/main", out)
        self.assertIn(self.backend, out)
        with open(self.marks) as f:
            self.assertNotIn("started", f.read(), "the build started")

    def test_a_clone_behind_its_origin_runs_when_allowed(self):
        self.advance_backend_origin()
        status, out = self.here(PL_ALLOW_STALE_BACKEND="1")
        self.assertEqual(status, 0, out)
        self.assertNotIn("behind its origin/main", out)

    def test_a_stage_that_never_uses_the_backend_runs_with_a_clone_behind(self):
        self.advance_backend_origin()
        proc = subprocess.run(["/bin/sh", os.path.join(self.app, "ios/Tools/nightly_ui_tests.sh"), "--here", "--only", "archive", "--no-post"],
                              env=self.env, capture_output=True, text=True, timeout=240)
        self.assertNotIn("behind its origin/main", proc.stdout + proc.stderr)

    def test_a_clone_level_with_its_origin_runs(self):
        status, out = self.here()
        self.assertEqual(status, 0, out)


if __name__ == "__main__":
    unittest.main()
