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

Intent (PLS-1003): on 6 December 2026 an `install` unloaded the job two hours into a run. launchd stopped the run with SIGTERM, so the
server's Thread Sanitizer stage became a failed row, and killed it 5 s later (its default ExitTimeOut) while it posted its summary, so
no commit status was put and its clones, checkouts and lock stayed. So install and uninstall leave a running job alone, and the job
gives a run launchd stops 120 s to post its result and clean up.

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
# Records each call; `print` answers what launchctl-print.txt in HOME holds, as launchd prints a loaded job (nothing when it is not loaded).
LAUNCHCTL = '#!/bin/sh\necho "$*" >> "$HOME/launchctl.txt"\n[ "$1" = print ] && [ -f "$HOME/launchctl-print.txt" ] && cat "$HOME/launchctl-print.txt"\nexit 0\n'
# The top of what `launchctl print gui/<uid>/<label>` printed for this job during the 6 December 2026 run, and after it ended.
RUNNING = "gui/502/com.rojcarranza.praiselineup.nightly = {\n\tactive count = 1\n\tstate = running\n\tprogram = /bin/sh\n\tpid = 56983\n}\n"
NOT_RUNNING = ("gui/502/com.rojcarranza.praiselineup.nightly = {\n\tactive count = 0\n\tstate = not running\n\tprogram = /bin/sh\n"
               "\tevent channels = {\n\t\t\"com.apple.launchd.calendarinterval\" = {\n\t\t\tstate = active\n\t\t}\n\t}\n}\n")


def stand_in(folder, name, body):
    path = os.path.join(folder, name)
    with open(path, "w") as f:
        f.write(body)
    os.chmod(path, 0o755)
    return path


def run_installer(home, command="install", path_before="", path_after=None):
    """Runs the real nightly_install.sh <command> with HOME at home and a stand-in launchctl first on PATH, then path_before, then
    path_after (this shell's PATH unless given); returns the finished process."""
    bins = os.path.join(home, "bin")
    os.makedirs(bins, exist_ok=True)
    stand_in(bins, "launchctl", LAUNCHCTL)
    after = os.environ["PATH"] if path_after is None else path_after
    env = dict(os.environ, HOME=home, PATH=":".join(p for p in (bins, path_before, after) if p))
    env.pop("PL_NIGHTLY_ISSUE", None)
    return subprocess.run(["/bin/sh", os.path.join(TOOLS, "nightly_install.sh"), command], env=env, capture_output=True, text=True)


def job_file(home):
    return os.path.join(home, "Library", "LaunchAgents", "com.rojcarranza.praiselineup.nightly.plist")


def install(home, path_before="", path_after=None):
    """Runs the real install as run_installer does; returns the job's file, read as launchd reads it, its path, and what install printed
    on stderr."""
    done = run_installer(home, "install", path_before, path_after)
    if done.returncode != 0:
        raise AssertionError(f"install exited {done.returncode}: {done.stderr}")
    with open(job_file(home), "rb") as f:
        return plistlib.load(f), job_file(home), done.stderr


def launchd_says(home, printed):
    with open(os.path.join(home, "launchctl-print.txt"), "w") as f:
        f.write(printed)


def calls(home):
    try:
        with open(os.path.join(home, "launchctl.txt")) as f:
            return f.read()
    except FileNotFoundError:
        return ""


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


class RunningJob(unittest.TestCase):
    """A run the job started is never stopped by install or uninstall (PLS-1003)."""

    def installed_earlier(self, home):
        """The job's file as an earlier install left it; returns its bytes."""
        os.makedirs(os.path.dirname(job_file(home)))
        earlier = b"<plist><dict><key>Label</key><string>com.rojcarranza.praiselineup.nightly</string></dict></plist>\n"
        with open(job_file(home), "wb") as f:
            f.write(earlier)
        return earlier

    def test_install_leaves_a_running_job_alone(self):
        with tempfile.TemporaryDirectory() as home:
            earlier = self.installed_earlier(home)
            launchd_says(home, RUNNING)
            done = run_installer(home, "install")
            with open(job_file(home), "rb") as f:
                kept = f.read()
            made = calls(home)
        self.assertEqual(done.returncode, 3, done.stderr)
        self.assertIn("process 56983", done.stderr, "the refusal must name the run it protects")
        self.assertNotIn("bootout", made, "unloading the job stops the run it started")
        self.assertNotIn("bootstrap", made)
        self.assertEqual(kept, earlier, "a refused install must leave the job's file as the loaded job has it")

    def test_uninstall_leaves_a_running_job_alone(self):
        with tempfile.TemporaryDirectory() as home:
            self.installed_earlier(home)
            launchd_says(home, RUNNING)
            done = run_installer(home, "uninstall")
            still_there = os.path.exists(job_file(home))
            made = calls(home)
        self.assertEqual(done.returncode, 3, done.stderr)
        self.assertNotIn("bootout", made)
        self.assertTrue(still_there)

    def test_install_reloads_a_job_that_is_not_running(self):
        with tempfile.TemporaryDirectory() as home:
            self.installed_earlier(home)
            launchd_says(home, NOT_RUNNING)    # its calendar channel's own "state = active" line is not the job's state
            job, path, _ = install(home)
            made = calls(home)
        self.assertIn(f"bootout gui/{os.getuid()}/com.rojcarranza.praiselineup.nightly", made)
        self.assertIn(f"bootstrap gui/{os.getuid()} {path}", made)
        self.assertEqual(job.get("ProcessType"), "Interactive", "install did not write the new job")

    def test_a_stopped_run_has_time_to_post_its_result(self):
        with tempfile.TemporaryDirectory() as home:
            job, _, _ = install(home)
        self.assertEqual(job.get("ExitTimeOut"), 120, "with launchd's default of 5 s a stopped run is killed while it posts its result")


if __name__ == "__main__":
    unittest.main()
