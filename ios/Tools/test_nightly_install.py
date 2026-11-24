#!/usr/bin/env python3
"""Tests for the launchd job nightly_install.sh writes.

Intent (issue #596): the nightly run is not throttled when the Mac is busy. Without a ProcessType launchd starts the job in its
default class, which throttles its CPU and I/O: on a Mac at a load average of 650 to 960, a CPU benchmark started that way did on
average a third of the work it did started as Interactive, and the 19 November 2026 run ran out of time. So the job nightly_install.sh
loads is an Interactive one, the class launchd gives apps.

Intent (issue #756): the job comments each run's summary on the results issue with gh, and launchd gives it only the PATH in its
file. On a Mac with gh from nix-darwin, in /run/current-system/sw/bin, that PATH had no gh, and the first run there could not comment.
So the job's PATH ends with the folder the shell that runs `install` finds gh in, after the folders it had, so git, python3 and xcrun
stay the ones the run used before.

The tests run the real `install` with a scratch HOME and a stand-in launchctl on PATH, so nothing is scheduled on this Mac, and read
the job's file as launchd would. Run with: python3 ios/Tools/test_nightly_install.py
"""

import os
import plistlib
import shutil
import subprocess
import tempfile
import unittest

TOOLS = os.path.dirname(os.path.abspath(__file__))
LAUNCHCTL = '#!/bin/sh\necho "$*" >> "$HOME/launchctl.txt"\n'


def stand_in(folder, name, body):
    path = os.path.join(folder, name)
    with open(path, "w") as f:
        f.write(body)
    os.chmod(path, 0o755)
    return path


def install(home, path_before=""):
    """Runs the real install with HOME at home and a stand-in launchctl first on PATH, then path_before; returns the job's file,
    read as launchd reads it, and its path."""
    bins = os.path.join(home, "bin")
    os.mkdir(bins)
    stand_in(bins, "launchctl", LAUNCHCTL)
    env = dict(os.environ, HOME=home, PATH=":".join(p for p in (bins, path_before, os.environ["PATH"]) if p))
    env.pop("PL_NIGHTLY_ISSUE", None)
    subprocess.run(["/bin/sh", os.path.join(TOOLS, "nightly_install.sh"), "install"], env=env, check=True,
                   capture_output=True, text=True)
    path = os.path.join(home, "Library", "LaunchAgents", "com.rojcarranza.praiselineup.nightly.plist")
    with open(path, "rb") as f:
        return plistlib.load(f), path


class NightlyJob(unittest.TestCase):
    def test_the_job_is_loaded_as_an_interactive_one(self):
        with tempfile.TemporaryDirectory() as home:
            job, path = install(home)
            with open(os.path.join(home, "launchctl.txt")) as f:
                loaded = f.read()
        self.assertEqual(job.get("ProcessType"), "Interactive")
        self.assertEqual(job.get("StartInterval"), 900, "the job must check every 15 minutes (PLS-675)")
        self.assertNotIn("StartCalendarInterval", job, "a fixed time of night would not start a run on a new commit")
        self.assertEqual(job["EnvironmentVariables"]["PL_NIGHTLY_ISSUE"], "690", "the job must comment each result on the results issue")
        self.assertIn(f"bootstrap gui/{os.getuid()} {path}", loaded, "install did not load the job it wrote")

    def test_the_job_finds_gh_where_install_finds_it(self):
        with tempfile.TemporaryDirectory() as home:
            nix = os.path.join(home, "run", "current-system", "sw", "bin")    # where nix-darwin puts gh, beside its own git
            os.makedirs(nix)
            stand_in(nix, "gh", "#!/bin/sh\nexit 0\n")
            nix_git = stand_in(nix, "git", "#!/bin/sh\nexit 0\n")
            job, _ = install(home, path_before=nix)
            job_path = job["EnvironmentVariables"]["PATH"]
            git_for_the_job = shutil.which("git", path=job_path)
        self.assertEqual(job_path.split(":")[-1], nix, "the job's PATH does not end with the folder install found gh in")
        self.assertIsNotNone(git_for_the_job)
        self.assertNotEqual(git_for_the_job, nix_git, "gh's folder changed which git the run uses")


if __name__ == "__main__":
    unittest.main()
