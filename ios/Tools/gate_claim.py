#!/usr/bin/env python3
"""Make the current working copy reach the Mac's one no-mistakes gate, without `no-mistakes init`.

Every task copy on a Mac shares one git config, so `remote.no-mistakes.url` names one gate for all of them. no-mistakes finds a
repository by the working copy's own folder (its `repos.working_path`), so a copy it never registered answers "repo not initialized",
and `no-mistakes init` there makes a second gate and rewrites the shared remote to it, which sends every other copy's push to the
wrong gate. The gate folder holds no path of its own, so pointing the remote's gate row at this copy is all a copy needs: the same
move `init` makes when the registered folder has gone, which it refuses while that folder still exists.

Run it from the copy before its first gate run. It changes nothing while any run of that gate is unfinished, because the run's copy
is the registered one. The copy that held the row loses it and claims it again when it next needs the gate.
"""

import os
import sqlite3
import subprocess
import sys

TERMINAL = ("cancelled", "completed", "failed", "handed_off")


def git(*args):
    return subprocess.run(["git", *args], capture_output=True, text=True).stdout.strip()


def claim(db_path, gate_url, folder):
    """Returns (exit code, message)."""
    gate_id = os.path.basename(gate_url.rstrip("/"))
    if not gate_id.endswith(".git"):
        return 1, f"remote.no-mistakes.url {gate_url!r} is not a gate folder (<id>.git)"
    gate_id = gate_id[: -len(".git")]
    if not os.path.exists(db_path):
        return 1, f"no no-mistakes database at {db_path}"
    db = sqlite3.connect(db_path, timeout=30)
    try:
        row = db.execute("SELECT working_path FROM repos WHERE id = ?", (gate_id,)).fetchone()
        if row is None:
            return 1, f"gate {gate_id} is not registered; this copy cannot claim it"
        if row[0] == folder:
            return 0, f"{folder} already holds gate {gate_id}"
        other = db.execute("SELECT id FROM repos WHERE working_path = ?", (folder,)).fetchone()
        if other is not None:
            return 1, f"{folder} is registered with gate {other[0]}, not {gate_id}; run no-mistakes eject here first"
        marks = ",".join("?" * len(TERMINAL))
        busy = db.execute(
            f"SELECT branch, status FROM runs WHERE repo_id = ? AND status NOT IN ({marks})", (gate_id, *TERMINAL)
        ).fetchall()
        if busy:
            runs = ", ".join(f"{b} ({s})" for b, s in busy)
            return 1, f"gate {gate_id} has unfinished runs ({runs}); run this again once they end"
        with db:
            db.execute("UPDATE repos SET working_path = ? WHERE id = ?", (folder, gate_id))
        return 0, f"gate {gate_id} now belongs to {folder} (it was {row[0]})"
    finally:
        db.close()


def main():
    folder = os.path.realpath(git("rev-parse", "--show-toplevel"))
    gate_url = git("config", "--get", "remote.no-mistakes.url")
    if not folder or not gate_url:
        print("Run this inside a working copy that has the no-mistakes remote.", file=sys.stderr)
        return 1
    home = os.environ.get("NM_HOME") or os.path.expanduser("~/.no-mistakes")
    code, message = claim(os.path.join(home, "state.sqlite"), gate_url, folder)
    print(message, file=sys.stderr if code else sys.stdout)
    return code


if __name__ == "__main__":
    sys.exit(main())
