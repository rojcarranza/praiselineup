#!/usr/bin/env python3
"""Tests for gate_claim.py, which points the Mac's one no-mistakes gate at the current working copy.

Intent (the task "register every PraiseLineup copy on roj with one gate"): a task copy that no-mistakes never registered reaches the
shared gate without `no-mistakes init`, which would make a second gate and rewrite the shared remote. It must not move the gate
while one of its runs is unfinished.

The database has the columns no-mistakes' own schema gives `repos` and `runs` that the script reads; the rows are the shapes a
roj database holds (a registered task copy, runs by status). Run with: python3 ios/Tools/test_gate_claim.py
"""

import os
import sqlite3
import sys
import tempfile
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import gate_claim  # noqa: E402

WORK = "/Users/roj/Library/Application Support/infinitary/work/worktrees"
GATE = "c159b45dfc50"
GATE_URL = f"/Users/roj/.no-mistakes/repos/{GATE}.git"


class GateClaimTests(unittest.TestCase):
    def setUp(self):
        folder = tempfile.mkdtemp()
        self.db_path = os.path.join(folder, "state.sqlite")
        db = sqlite3.connect(self.db_path)
        db.executescript(
            """
            CREATE TABLE repos (id TEXT PRIMARY KEY, working_path TEXT NOT NULL UNIQUE);
            CREATE TABLE runs (id INTEGER PRIMARY KEY, repo_id TEXT NOT NULL REFERENCES repos(id),
                               branch TEXT NOT NULL, status TEXT NOT NULL DEFAULT 'pending');
            """
        )
        db.execute("INSERT INTO repos VALUES (?, ?)", (GATE, f"{WORK}/89e12a12"))
        db.execute("INSERT INTO repos VALUES ('5144dcaef929', ?)", (f"{WORK}/40f59f40",))
        db.commit()
        db.close()

    def runs(self, *statuses):
        db = sqlite3.connect(self.db_path)
        for status in statuses:
            db.execute("INSERT INTO runs (repo_id, branch, status) VALUES (?, 'inf/x', ?)", (GATE, status))
        db.commit()
        db.close()

    def path_of(self, gate_id):
        db = sqlite3.connect(self.db_path)
        row = db.execute("SELECT working_path FROM repos WHERE id = ?", (gate_id,)).fetchone()
        db.close()
        return row[0]

    def test_an_unregistered_copy_takes_the_gate_once_its_runs_ended(self):
        self.runs("completed", "failed", "cancelled", "handed_off")
        code, _ = gate_claim.claim(self.db_path, GATE_URL, f"{WORK}/77524ec8")
        self.assertEqual(code, 0)
        self.assertEqual(self.path_of(GATE), f"{WORK}/77524ec8")

    def test_a_run_in_progress_keeps_the_gate_where_it_is(self):
        for status in ("running", "pending"):
            with self.subTest(status=status):
                self.runs("completed", status)
                code, message = gate_claim.claim(self.db_path, GATE_URL, f"{WORK}/77524ec8")
                self.assertEqual(code, 1)
                self.assertIn("unfinished runs", message)
                self.assertEqual(self.path_of(GATE), f"{WORK}/89e12a12")
                sqlite3.connect(self.db_path).execute("DELETE FROM runs").connection.commit()

    def test_the_copy_that_holds_the_gate_changes_nothing(self):
        self.runs("running")
        code, _ = gate_claim.claim(self.db_path, GATE_URL, f"{WORK}/89e12a12")
        self.assertEqual(code, 0)
        self.assertEqual(self.path_of(GATE), f"{WORK}/89e12a12")

    def test_a_copy_with_a_gate_of_its_own_is_left_alone(self):
        code, message = gate_claim.claim(self.db_path, GATE_URL, f"{WORK}/40f59f40")
        self.assertEqual(code, 1)
        self.assertIn("5144dcaef929", message)
        self.assertEqual(self.path_of(GATE), f"{WORK}/89e12a12")

    def test_a_remote_that_names_no_registered_gate_is_refused(self):
        code, _ = gate_claim.claim(self.db_path, "/Users/roj/.no-mistakes/repos/ffffffffffff.git", f"{WORK}/77524ec8")
        self.assertEqual(code, 1)


if __name__ == "__main__":
    unittest.main()
