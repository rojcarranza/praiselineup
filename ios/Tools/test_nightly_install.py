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

Intent (SCR-693, the captain's words: "yes, use gh-axi for all, don't ever use raw gh"): the post now goes through gh-axi, which runs gh
underneath, so the job's PATH ends with the folders `install` finds gh-axi and gh in.

Intent (PLS-868): every full run on the runner Mac failed its "Release archive, unsigned" row with "infisical: command not found", because
that Mac had no infisical and nothing said so when the job was installed. So the job's PATH also ends with the folder `install` finds
infisical in, as on a Mac that has it from a nix profile, and `install` warns when this shell finds no infisical.

Intent (PLS-993, the captain's words: "we can run in firstmate or thirdmate which has capacity and no busy to run to make sure it would
run"): each Mac with the job starts the run at 1:00 AM as the scheduled start, --scheduled, which waits while the Mac is busy and stands
down when another Mac claimed the commit; a run started by hand has no --scheduled and never waits.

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


def install(home, path_before="", path_after=None):
    """Runs the real install with HOME at home and a stand-in launchctl first on PATH, then path_before, then path_after (this shell's
    PATH unless given); returns the job's file, read as launchd reads it, its path, and what install printed on stderr."""
    bins = os.path.join(home, "bin")
    os.mkdir(bins)
    stand_in(bins, "launchctl", LAUNCHCTL)
    after = os.environ["PATH"] if path_after is None else path_after
    env = dict(os.environ, HOME=home, PATH=":".join(p for p in (bins, path_before, after) if p))
    env.pop("PL_NIGHTLY_ISSUE", None)
    done = subprocess.run(["/bin/sh", os.path.join(TOOLS, "nightly_install.sh"), "install"], env=env, check=True,
                          capture_output=True, text=True)
    path = os.path.join(home, "Library", "LaunchAgents", "com.rojcarranza.praiselineup.nightly.plist")
    with open(path, "rb") as f:
        return plistlib.load(f), path, done.stderr


class NightlyJob(unittest.TestCase):
    def test_the_job_is_loaded_as_an_interactive_one(self):
        with tempfile.TemporaryDirectory() as home:
            job, path, _ = install(home)
            with open(os.path.join(home, "launchctl.txt")) as f:
                loaded = f.read()
        self.assertEqual(job.get("ProcessType"), "Interactive")
        self.assertEqual(job.get("StartCalendarInterval"), {"Hour": 1, "Minute": 0}, "the job must run once a night at 1:00 AM (PLS-994)")
        self.assertNotIn("StartInterval", job, "a check every 15 minutes would start a run on each new commit")
        self.assertEqual(job["EnvironmentVariables"]["PL_NIGHTLY_ISSUE"], "690", "the job must comment each result on the results issue")
        self.assertIn(f"bootstrap gui/{os.getuid()} {path}", loaded, "install did not load the job it wrote")

    def test_the_job_starts_the_run_as_the_scheduled_start(self):
        with tempfile.TemporaryDirectory() as home:
            job, _, _ = install(home)
        self.assertEqual(job["ProgramArguments"], ["/bin/sh", os.path.join(TOOLS, "nightly_ui_tests.sh"), "--scheduled"],
                         "without --scheduled a busy Mac would claim the night at 1:00 AM instead of leaving it to a free one")

    def test_the_job_finds_gh_axi_and_gh_where_install_finds_them(self):
        with tempfile.TemporaryDirectory() as home:
            nix = os.path.join(home, "run", "current-system", "sw", "bin")    # where nix-darwin puts gh and gh-axi, beside its own git
            os.makedirs(nix)
            stand_in(nix, "gh", "#!/bin/sh\nexit 0\n")
            stand_in(nix, "gh-axi", "#!/bin/sh\nexit 0\n")
            nix_git = stand_in(nix, "git", "#!/bin/sh\nexit 0\n")
            job, _, _ = install(home, path_before=nix)
            job_path = job["EnvironmentVariables"]["PATH"]
            git_for_the_job = shutil.which("git", path=job_path)
            axi_for_the_job = shutil.which("gh-axi", path=job_path)
            gh_for_the_job = shutil.which("gh", path=job_path)
        self.assertEqual(job_path.split(":")[-1], nix, "the job's PATH does not end with the folder install found gh-axi and gh in")
        self.assertEqual(axi_for_the_job, os.path.join(nix, "gh-axi"))
        self.assertEqual(gh_for_the_job, os.path.join(nix, "gh"), "gh-axi runs gh underneath, so gh must stay on the job's PATH")
        self.assertIsNotNone(git_for_the_job)
        self.assertNotEqual(git_for_the_job, nix_git, "gh's folder changed which git the run uses")

    def test_gh_axi_and_gh_in_different_folders_both_reach_the_job_path(self):
        with tempfile.TemporaryDirectory() as home:
            axi_dir = os.path.join(home, "axi")
            gh_dir = os.path.join(home, "ghdir")
            os.makedirs(axi_dir)
            os.makedirs(gh_dir)
            stand_in(axi_dir, "gh-axi", "#!/bin/sh\nexit 0\n")
            stand_in(gh_dir, "gh", "#!/bin/sh\nexit 0\n")
            job, _, _ = install(home, path_before=axi_dir + ":" + gh_dir)
            job_path = job["EnvironmentVariables"]["PATH"].split(":")
        self.assertEqual(job_path[-2:], [axi_dir, gh_dir])

    def test_the_job_finds_infinitary_axi_where_install_finds_it(self):
        with tempfile.TemporaryDirectory() as home:
            app_bin = os.path.join(home, "axi-bin")    # where the app keeps its commands; launchd's PATH has no such folder
            os.makedirs(app_bin)
            stand_in(app_bin, "infinitary-axi", "#!/bin/sh\nexit 0\n")
            job, _, _ = install(home, path_before=app_bin)
            job_path = job["EnvironmentVariables"]["PATH"]
            found = shutil.which("infinitary-axi", path=job_path)
        self.assertEqual(found, os.path.join(app_bin, "infinitary-axi"))

    def test_the_job_finds_infisical_where_install_finds_it(self):
        with tempfile.TemporaryDirectory() as home:
            profile_bin = os.path.join(home, ".nix-profile", "bin")    # where a Mac with infisical from a nix profile keeps it
            os.makedirs(profile_bin)
            stand_in(profile_bin, "infisical", "#!/bin/sh\nexit 0\n")
            job, _, said = install(home, path_before=profile_bin)
            job_path = job["EnvironmentVariables"]["PATH"].split(":")
        self.assertIn(profile_bin, job_path, "the job's PATH lacks the folder install found infisical in")
        self.assertNotIn("infisical", said)

    def test_install_warns_when_it_finds_no_infisical(self):
        with tempfile.TemporaryDirectory() as home:
            # launchd's own folders and nothing else, as on the runner Mac before it had infisical
            job, _, said = install(home, path_after="/usr/bin:/bin:/usr/sbin:/sbin")
        self.assertIn("finds no infisical", said)
        self.assertIn("Release archive, unsigned", said, "the warning must name the row that will fail")
        self.assertEqual(job.get("ProcessType"), "Interactive", "the warning must not stop install from writing the job")


if __name__ == "__main__":
    unittest.main()
