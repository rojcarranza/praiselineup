"""Which commits a passing nightly full run tested, for release.py upload (PLS-565 option B, piece 4; PLS-684; PLS-953).

The nightly run (ios/Tools/nightly_ui_tests.sh) writes `result` ("passed <commit>" or "failed <commit>") in its folder under the
nightly folder's `runs`. `upload` reads this Mac's results, and those of the Macs named in PL_NIGHTLY_REMOTES or the nightly folder's
`remotes` file over ssh, with keys only. A run started without the person's shell variables, such as one Infinitary's secret-approval
card starts, has no SSH_AUTH_SOCK; `use_launchd_ssh_agent` then gives it the agent launchd keeps for this Mac's login session, since
without an agent ssh cannot use a key with a passphrase and the other Mac refuses it (docs/RELEASING.md, step 3a).
"""

import os
import re
import stat
import subprocess
import sys

NIGHTLY_HOME = os.environ.get("PL_NIGHTLY_HOME") or os.path.expanduser("~/Library/Application Support/PraiseLineup/nightly")
# ssh destinations (space separated, such as "ci@build-mac") of other Macs whose nightly run may cover an upload: their `result` files
# are read over ssh, in the same folder as here. They come from PL_NIGHTLY_REMOTES, which wins when set, else from the `remotes` file
# in the nightly folder (so the Mac that cuts releases keeps them without an environment variable). Neither, nothing is run.
def read_nightly_remotes(home, environ=None):
    """The ssh destinations to read, from PL_NIGHTLY_REMOTES when it is set (even empty: no remote), else from the file `remotes` in
    the nightly folder, one destination or more on a line, blank lines and `#` comments ignored. No file, nothing is read."""
    environ = os.environ if environ is None else environ
    if "PL_NIGHTLY_REMOTES" in environ:
        return environ["PL_NIGHTLY_REMOTES"].split()
    try:
        with open(os.path.join(home, "remotes")) as f:
            return [word for line in f for word in line.split("#", 1)[0].split()]
    except OSError:
        return []


NIGHTLY_REMOTES = read_nightly_remotes(NIGHTLY_HOME)
REMOTE_RUNS = '"$HOME/Library/Application Support/PraiseLineup/nightly/runs"'
SSH_DESTINATION = re.compile(r"^[A-Za-z0-9_][A-Za-z0-9_.@:-]*$")
FULL_COMMIT = re.compile(r"^[0-9a-f]{40}$")


def passed_commit(text):
    """The commit in a `result` file that reads "passed <full commit>"; None for anything else."""
    try:
        status, commit = text.split()
    except ValueError:
        return None
    return commit if status == "passed" and FULL_COMMIT.match(commit) else None


def nightly_passed_commits(home):
    """Every commit a full nightly run passed, from the `result` files in its runs folder."""
    found = []
    runs = os.path.join(home, "runs")
    for name in sorted(os.listdir(runs)) if os.path.isdir(runs) else []:
        try:
            with open(os.path.join(runs, name, "result")) as f:
                commit = passed_commit(f.read())
        except OSError:
            continue
        if commit:
            found.append(commit)
    return found


def remote_passed_commits(destination):
    """Every commit a full nightly run passed on another Mac, read over ssh (keys only, never a prompt). A Mac that cannot be
    reached, or a destination that is not a plain ssh destination, covers nothing."""
    if not SSH_DESTINATION.match(destination):
        print(f"ignoring PL_NIGHTLY_REMOTES entry {destination!r}: not an ssh destination", file=sys.stderr)
        return []
    try:
        done = subprocess.run(["ssh", "-n", "-o", "BatchMode=yes", "-o", "ConnectTimeout=15", "--", destination,
                               f'for f in {REMOTE_RUNS}/*/result; do cat "$f"; done'],
                              capture_output=True, text=True, timeout=60)
    except (OSError, subprocess.TimeoutExpired) as e:
        print(f"could not read the nightly results of {destination}: {e}", file=sys.stderr)
        return []
    if done.returncode != 0:
        print(f"reading the nightly results of {destination} failed (ssh exit {done.returncode}): {done.stderr.strip()}", file=sys.stderr)
        if not os.environ.get("SSH_AUTH_SOCK"):
            print("This run has no ssh agent: SSH_AUTH_SOCK is not set and launchd names none, so ssh can use only a key without a "
                  "passphrase (docs/RELEASING.md, step 3a).", file=sys.stderr)
    return [c for c in map(passed_commit, done.stdout.splitlines()) if c]


def all_passed_commits(home, remotes=()):
    """Every commit a passing nightly full run tested, here or on one of the `remotes`, each place read once."""
    passed = set(nightly_passed_commits(home))
    for destination in remotes:
        passed.update(remote_passed_commits(destination))
    return passed


def use_launchd_ssh_agent(environ):
    """Sets SSH_AUTH_SOCK in `environ`, when it is not set, to the agent launchd keeps for this Mac's login session (`launchctl getenv
    SSH_AUTH_SOCK`), if that names a socket, so ssh and git started from here log in with the agent's keys."""
    if environ.get("SSH_AUTH_SOCK"):
        return
    try:
        done = subprocess.run(["launchctl", "getenv", "SSH_AUTH_SOCK"], capture_output=True, text=True, timeout=10)
        agent = done.stdout.strip()
        if done.returncode != 0 or not agent or not stat.S_ISSOCK(os.stat(agent).st_mode):
            return
    except (OSError, subprocess.TimeoutExpired):
        return
    print(f"SSH_AUTH_SOCK is not set: using the ssh agent launchd keeps for this Mac ({agent})", file=sys.stderr)
    environ["SSH_AUTH_SOCK"] = agent
