#!/usr/bin/env python3
"""Tests for how nightly_ui_tests.sh and nightly_summary.py report a run that was stopped (PLS-175).

Intent (PLS-175, the captain's words: "Find why the last nightly run stopped at its build"): a gate agent's
`timeout 3 nightly_ui_tests.sh --here --only tsan` stopped the build with a TERM, left stages.tsv empty, and the
run wrote "All stages passed." under "Nightly failed" into the real nightly folder and moved `latest`. So:
a run with no finished stage reads as failed, a stop records the stage it cut short and stops that build,
and a trial never moves `latest`.

Intent (issue #180): a nightly run whose stages all passed exits 0, records no extra failed rows, and its cleanup always
deletes its simulator clones, checkouts and lock. On the Mac, cleanup stopped the total-limit timer's sleep before the
timer's own shell; that shell then wrote "the nightly run hit its total time limit" and sent the script a TERM, whose
trap exited inside cleanup, so a passed journey run exited 1 and left two clones, both checkouts and the lock.

Intent (issue #182): a run stopped mid-stage by a signal to the script alone, as the total limit's kill $$ sends, ends the
stage's watchdog and phase D's background run with it, so nothing of the run writes into its logs or signals a process
after the script has exited. Before, the watchdog's sleep stayed behind and, once the stage limit passed, wrote "stopped
after N seconds" into the log and ran killtree on the old xcodebuild's pid.

Intent (issue #596): on a busy night the run still gives every stage a real result and ends before its total limit. On
19 November 2026 the two UI stages, which ran first and one after the other, each used up the 9000-second stage limit, the
total limit then stopped the live sync stage, and the journey and both Thread Sanitizer stages never ran. So the short stages
run before the UI stages, the iPhone and iPad UI stages run side by side (PL_NIGHTLY_UI_LANES=together; test_nightly_ui_lanes.py has the default order), a stage stops in time for the run to end by itself
inside its total limit, and a stop while the UI stages run records both and leaves nothing of them running. The UI stages now
run after the journey and must not run with its settings: its PL_SHOTS_DIR would turn on every screenshot harness in them, and
its PL_JOURNEY_PHASE would run a journey phase in them instead of skipping it. A stage a limit stopped ends its log with the
line that says so: on 19 November 2026 the stopped xcodebuild's "** BUILD INTERRUPTED **" overwrote "stopped after 9000 seconds".
On 20 November 2026, the first night in that order, every other stage gave a result but the stage limit still stopped both UI
stages, with more than 2 hours 40 minutes of the run's 6 hours unused; nothing waits for the UI stages, so they stop only at the
run's deadline.

Intent (a stage's Failed count includes every test xcodebuild lists under Failing tests): on 20 November 2026 two race reports
each ended the app's test process under the Thread Sanitizer, and the stage read 0 failed from its log, whose totals leave out
every test of an ended process. So the stage writes its result bundle into the run folder and its row reads the bundle;
test_nightly_summary.py owns how the bundle and the log are read.

Intent (PLS-684, the captain's words: "Move the nightly run to rojs-air now", issue #716): the run fits a Mac with 24 GB of memory
and keeps its folder small. Each UI stage uses one simulator by default (an iPhone's and an iPad's, PL_NIGHTLY_UI_WORKERS
more), so memory does not sit at the warning level for hours; a full run fast-forwards its own clean clone of main first,
when no run holds the lock, and starts again from the new files when the tools changed, so a Mac never runs an older script than
main has; every run deletes its derived data when it ends and the next run deletes what a killed one left, and a run older than 14 days
keeps only its result (which release.py upload reads) and its summary.

Everything runs in a scratch PL_NIGHTLY_HOME with stand-ins for xcodebuild, xcrun, osascript and caffeinate on
PATH; no simulator and no real nightly folder is touched. Run with: python3 ios/Tools/test_nightly_stop.py
"""

import json
import os
import re
import signal
import subprocess
import sys
import tempfile
import time
import unittest

from test_nightly_summary import CRASHED_NIGHT, CRASHED_NIGHT_BUNDLE

TOOLS = os.path.dirname(os.path.abspath(__file__))
SCRIPT = os.path.join(TOOLS, "nightly_ui_tests.sh")
SUMMARY = os.path.join(TOOLS, "nightly_summary.py")

XCODEBUILD = """#!/bin/sh
# Prints what the real build printed before the stop, then works for a minute, noting the signal that stops it.
echo "started $$" >> "$PL_MARKS"
trap 'echo "got TERM" >> "$PL_MARKS"; exit 143' TERM
printf 'Resolve Package Graph\\nChecking out 5.0.1 of package ios-sdk\\n'
i=0; while [ $i -lt 60 ]; do sleep 1; i=$((i+1)); done
echo "** TEST BUILD SUCCEEDED **"
"""
XCRUN = """#!/bin/sh
case "$1 $2" in
  "simctl list") echo "    PL-gate iPhone 18 Pro (11111111-2222-3333-4444-555555555555) (Shutdown)" ;;
  "simctl clone") echo "AAAAAAAA-0000-0000-0000-000000000001" ;;
esac
exit 0
"""
OSASCRIPT = '#!/bin/sh\necho "notification: $*" >> "$PL_MARKS"\n'
CAFFEINATE = "#!/bin/sh\nexit 0\n"


def summary_cli(*args):
    return subprocess.run([sys.executable, "-I", SUMMARY, *args], capture_output=True, text=True, check=True).stdout


def left_of_run(pgid):
    """The processes still in the run's process group: the script runs without job control, so all it starts stays there."""
    out = subprocess.run(["ps", "-A", "-o", "pgid=,pid=,command="], capture_output=True, text=True, check=True).stdout
    return [line.strip() for line in out.splitlines() if line.split()[0] == str(pgid)]


def end_group(pgid):
    """Stops what a failing run left behind, so it does not run on after the test."""
    try:
        os.killpg(pgid, signal.SIGKILL)
    except ProcessLookupError:
        pass


def wait_for_mark(test, marks, mark, proc, wait=30):
    deadline = time.monotonic() + wait
    while time.monotonic() < deadline and proc.poll() is None:
        with open(marks) as f:
            if mark in f.read():
                return
        time.sleep(0.1)
    test.fail(f"the run never got to {mark!r}")


class ZeroRowSummary(unittest.TestCase):
    def test_no_stage_finished_is_a_failure_that_says_so(self):
        with tempfile.NamedTemporaryFile("w", suffix=".tsv") as rows:
            self.assertEqual(summary_cli("overall", rows.name).strip(), "failed")
            text = summary_cli("report", rows.name, "abc1234", "2026-11-08-180047", "/run")
        self.assertIn("Nightly failed", text)
        self.assertIn("No stage finished", text)
        self.assertNotIn("All stages passed", text)

    def test_all_passed_still_says_so(self):
        with tempfile.NamedTemporaryFile("w", suffix=".tsv") as rows:
            rows.write("build\tpassed\t1\t0\t0\t\n")
            rows.flush()
            text = summary_cli("report", rows.name, "abc1234", "stamp", "/run")
        self.assertIn("Nightly passed", text)
        self.assertIn("All stages passed.", text)


class StoppedRun(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        bins = os.path.join(self.tmp.name, "bin")
        os.mkdir(bins)
        for name, body in (("xcodebuild", XCODEBUILD), ("xcrun", XCRUN), ("osascript", OSASCRIPT), ("caffeinate", CAFFEINATE)):
            path = os.path.join(bins, name)
            with open(path, "w") as f:
                f.write(body)
            os.chmod(path, 0o755)
        self.home = os.path.join(self.tmp.name, "nightly")
        self.marks = os.path.join(self.tmp.name, "marks.txt")
        open(self.marks, "w").close()
        self.env = dict(os.environ, PATH=bins + ":" + os.environ["PATH"], PL_NIGHTLY_HOME=self.home, PL_MARKS=self.marks)

    def run_script(self, args, stop_in_build=False, env=None):
        """Runs the script in its own process group; with stop_in_build, once the build has started (its stand-in marks it)
        sends the group a TERM, as timeout(1) does. A fixed wait of 3 seconds was not enough on a Mac at a load average of 850:
        the TERM came before the script had made its run folder."""
        proc = subprocess.Popen(["/bin/sh", SCRIPT, *args], env=env or self.env, start_new_session=True,
                                stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
        self.addCleanup(end_group, proc.pid)
        if stop_in_build:
            wait_for_mark(self, self.marks, "started", proc)
            os.killpg(proc.pid, signal.SIGTERM)
        try:
            out, _ = proc.communicate(timeout=120)
        except subprocess.TimeoutExpired:
            os.killpg(proc.pid, signal.SIGKILL)
            self.fail("the script did not end after the stop")
        return proc.returncode, out

    def only_run(self):
        runs = os.path.join(self.home, "runs")
        names = os.listdir(runs)
        self.assertEqual(len(names), 1)
        return os.path.join(runs, names[0])

    def test_a_stop_during_the_build_is_a_failed_stage_and_stops_the_build(self):
        status, _ = self.run_script(["--here", "--only", "tsan"], stop_in_build=True)
        run = self.only_run()
        self.assertNotEqual(status, 0)
        with open(os.path.join(run, "stages.tsv")) as f:
            stages = f.read()
        self.assertIn("failed", stages)
        self.assertIn("SIGTERM", stages)
        with open(os.path.join(run, "summary.md")) as f:
            text = f.read()
        self.assertIn("Nightly failed", text)
        self.assertNotIn("All stages passed", text)
        self.assertIn("1 of 1 stages failed", text)
        with open(self.marks) as f:
            self.assertIn("got TERM", f.read(), "the build was not stopped")

    def test_a_trial_never_moves_latest(self):
        self.run_script(["--here", "--only", "tsan"], stop_in_build=True)
        self.assertFalse(os.path.lexists(os.path.join(self.home, "latest")))

    def test_a_stop_of_the_script_alone_ends_the_stage_watchdog_with_it(self):
        limit = 3
        proc = subprocess.Popen(["/bin/sh", SCRIPT, "--here", "--only", "tsan"], start_new_session=True,
                                env=dict(self.env, PL_NIGHTLY_STAGE_LIMIT=str(limit)),
                                stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
        self.addCleanup(end_group, proc.pid)
        wait_for_mark(self, self.marks, "started", proc)
        os.kill(proc.pid, signal.SIGTERM)    # the script alone, as the total-limit timer's kill $$ does
        proc.communicate(timeout=120)
        time.sleep(limit + 1)    # past the watchdog's deadline: it started with the build, before the stop
        with open(os.path.join(self.only_run(), "build.log")) as f:
            self.assertNotIn("stopped after", f.read(), "the stage's watchdog outlived the run and wrote into its log")
        self.assertEqual(left_of_run(proc.pid), [], "a process of the run outlived it")


# --- Issue #180: the end of a run whose stages all passed ---
SIMCTL = """#!/bin/sh
# xcrun with a device list in $PL_DEVICES: simctl clone adds a device and simctl delete removes it, so a test sees the clones left.
# simctl boot (and bootstatus -b) and simctl shutdown keep one file for each booted device in $PL_DEVICES.booted, where two stages booting at once cannot
# overwrite each other, and simctl list shows those devices as Booted. Each device line ends with a space after its state, as the real
# simctl list prints it.
# With PL_SLOW_DELETE set a delete takes two seconds, time for a test to signal the script while its cleanup runs.
# xcresulttool answers with the summary of a passed journey phase (phase E of a real nightly run).
[ "$1" = xcresulttool ] && { echo '{"devicesAndConfigurations":[{"device":{"architecture":"arm64","deviceId":"876AC43A-84E6-4AEF-B86F-B8EDAA6011A9","deviceName":"PL-nightly run 67708 leader","modelName":"iPhone 18 Pro","osBuildNumber":"24B8117","osVersion":"27.2","platform":"iOS Simulator"},"expectedFailures":0,"failedTests":0,"passedTests":1,"skippedTests":0,"testPlanConfiguration":{"configurationId":"1","configurationName":"Test Scheme Action"}}],"environmentDescription":"PraiseLineup · Built with macOS 27.2","expectedFailures":0,"failedTests":0,"finishTime":1794195433.144,"passedTests":1,"result":"Passed","runtimeWarnings":[],"skippedTests":0,"startTime":1794195425.926,"statistics":[],"testFailures":[],"title":"Test - PraiseLineup","topInsights":[],"totalTestCount":1}'; exit 0; }
[ "$1" = simctl ] || exit 0
case $2 in
  list)
    while IFS= read -r line; do
      id=$(printf '%s\\n' "$line" | sed -n 's/.* (\\([0-9A-F-]*\\)) (Shutdown) $/\\1/p')
      [ -n "$id" ] && [ -e "$PL_DEVICES.booted/$id" ] && line="${line% (Shutdown) } (Booted) "
      printf '%s\\n' "$line"
    done < "$PL_DEVICES" ;;
  boot) mkdir -p "$PL_DEVICES.booted"; touch "$PL_DEVICES.booted/$3" ;;
  bootstatus) [ "$4" = -b ] && { mkdir -p "$PL_DEVICES.booted"; touch "$PL_DEVICES.booted/$3"; } ;;
  shutdown) rm -f "$PL_DEVICES.booted/$3" ;;
  uninstall) echo "removed the app from $(sed -n "s/^ *PL-nightly run [0-9]* \\([a-z]*\\) ($3) .*/\\1/p" "$PL_DEVICES")" >> "$PL_MARKS" ;;
  clone) id=$(uuidgen); echo "    $4 ($id) (Shutdown) " >> "$PL_DEVICES"
    [ -z "${PL_SCRATCH_HOME:-}" ] || mkdir -p "$HOME/Library/Developer/CoreSimulator/Devices/$id/data"
    echo "$id" ;;
  delete)
    if [ -n "${PL_SLOW_DELETE:-}" ]; then echo "deleting $3" >> "$PL_MARKS"; sleep 2; fi
    grep -vF "($3)" "$PL_DEVICES" > "$PL_DEVICES.new"; mv "$PL_DEVICES.new" "$PL_DEVICES" ;;
esac
exit 0
"""
BUILD_PASSES = '#!/bin/sh\necho "** TEST BUILD SUCCEEDED **"\n'
# With PL_SLOW_PKILL set: the real pkill, then a pause, the order that lost the race on the Mac. Cleanup stops the total-limit
# timer's sleep with pkill; the pause lets the timer's own shell run on before cleanup's next step does anything.
PKILL = '#!/bin/sh\n/usr/bin/pkill "$@"; s=$?\n[ -n "${PL_SLOW_PKILL:-}" ] && sleep 1\nexit $s\n'
# The tested commit's Thread Sanitizer scripts print what real passing runs print (lines from the nightly's tsan logs).
APP_TSAN = ("#!/bin/sh\nprintf '\\t Executed 19 tests, with 0 failures (0 unexpected) in 0.174 (0.189) seconds\\n'\n"
            "echo '✔ Test run with 4 tests in 1 suite passed after 0.079 seconds.'\necho '** TEST SUCCEEDED **'\n")
SERVER_TSAN = ("#!/bin/sh\nprintf '\\t Executed 9 tests, with 0 failures (0 unexpected) in 0.013 (0.017) seconds\\n'\n"
               "echo '✔ Test run with 4 tests in 1 suite passed after 0.079 seconds.'\n")
DEVICE_BASE = "    PL-gate iPhone 18 Pro (11111111-2222-3333-4444-555555555555) (Shutdown) \n"


class ScratchCheckouts(unittest.TestCase):
    """A run of --ref origin/main --only <stage>, as a trial of a pushed commit runs. The app and the backend are scratch clones
    of scratch origins, so the run makes real checkouts of both with git and removes them."""
    only = "tsan"    # the stages to run, as --only takes them, separated by spaces
    xcodebuild = BUILD_PASSES
    xcrun = SIMCTL
    app_files = {}

    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        root = self.tmp.name
        gitconfig = os.path.join(root, "gitconfig")
        with open(gitconfig, "w") as f:
            f.write("[user]\n\tname = Nightly test\n\temail = nightly@example.invalid\n[commit]\n\tgpgsign = false\n")
        bins = os.path.join(root, "bin")
        os.mkdir(bins)
        for name, body in (("xcodebuild", self.xcodebuild), ("xcrun", self.xcrun), ("xcrun-devices", SIMCTL), ("pkill", PKILL),
                           ("osascript", OSASCRIPT), ("caffeinate", CAFFEINATE)):
            write(os.path.join(bins, name), body)
        self.home = os.path.join(root, "nightly")
        self.marks = os.path.join(root, "marks.txt")
        self.devices = os.path.join(root, "devices.txt")
        open(self.marks, "w").close()
        with open(self.devices, "w") as f:
            f.write(DEVICE_BASE)
        self.env = dict(os.environ, PATH=bins + ":" + os.environ["PATH"], PL_NIGHTLY_HOME=self.home, PL_MARKS=self.marks,
                        PL_DEVICES=self.devices, GIT_CONFIG_GLOBAL=gitconfig, GIT_CONFIG_NOSYSTEM="1", PL_NIGHTLY_QUIET_WAIT="0")
        for name in ("PL_NIGHTLY_ISSUE", "PL_NIGHTLY_TOTAL_LIMIT", "PL_NIGHTLY_END_RESERVE", "PL_NIGHTLY_STAGE_LIMIT",
                     "PL_SLOW_PKILL", "PL_SLOW_DELETE", "PL_UI_WORKS_FOR", "PL_NIGHTLY_UI_WORKERS", "PL_NIGHTLY_KEEP_DAYS", "PL_NIGHTLY_UPDATED"):
            self.env.pop(name, None)
        tools = {}
        for n in ("nightly_ui_tests.sh", "nightly_summary.py", "mac_quiet.py", "sanitizer_crash.py", "make_gate_simulator.sh", "settle_simulator.py", "slow_proxy.py", "remove_app.sh", "ios_project.sh", "store_look.sh"):
            with open(os.path.join(TOOLS, n)) as f:
                tools[f"ios/Tools/{n}"] = f.read()
        tools["ios/Tools/tsan_unit_tests.sh"] = APP_TSAN
        tools.update(self.app_files)
        self.app = self.clone_of_origin("app", tools)
        self.backend = self.clone_of_origin("backend", {"Package.swift": "// swift-tools-version:6.0\n",
                                                        "scripts/test-tsan.sh": SERVER_TSAN})
        self.env["PL_BACKEND_DIR"] = self.backend

    def git(self, cwd, *args):
        return subprocess.run(["git", *args], cwd=cwd, env=self.env, capture_output=True, text=True, check=True).stdout

    def clone_of_origin(self, name, files):
        origin = os.path.join(self.tmp.name, name + "-origin.git")
        clone = os.path.join(self.tmp.name, name)
        self.git(self.tmp.name, "init", "--quiet", "--bare", "-b", "main", origin)
        self.git(self.tmp.name, "init", "--quiet", "-b", "main", clone)
        for path, body in files.items():
            os.makedirs(os.path.dirname(os.path.join(clone, path)), exist_ok=True)
            write(os.path.join(clone, path), body)
        self.git(clone, "add", "-A")
        self.git(clone, "commit", "--quiet", "-m", "the tested commit")
        self.git(clone, "remote", "add", "origin", origin)
        self.git(clone, "push", "--quiet", "origin", "main")
        return clone

    def start(self, env):
        only = [a for stage in self.only.split() for a in ("--only", stage)]
        proc = subprocess.Popen(["/bin/sh", os.path.join(self.app, "ios/Tools/nightly_ui_tests.sh"), "--ref", "origin/main", *only],
                                env=env, start_new_session=True,
                                stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
        self.addCleanup(end_group, proc.pid)
        return proc

    def finish(self, proc, timeout=180):
        try:
            out, _ = proc.communicate(timeout=timeout)
        except subprocess.TimeoutExpired:
            proc.kill()
            self.fail("the run did not end")
        return proc.returncode, out

    def run_folder(self):
        runs = os.listdir(os.path.join(self.home, "runs"))
        self.assertEqual(len(runs), 1)
        return os.path.join(self.home, "runs", runs[0])

    def stages(self):
        with open(os.path.join(self.run_folder(), "stages.tsv")) as f:
            return [line.split("\t") for line in f.read().splitlines()]

    def marks_seen(self):
        with open(self.marks) as f:
            return f.read().splitlines()


class SkipsATestedVersion(ScratchCheckouts):
    """Intent (PLS-675, part 1; the captain's words: "Approve, let's follow kun's advise"): a run of origin/main stops
    early, writing no new result, when that commit already has a result file (passed or failed); --again runs it anyway."""
    only = "tsan"

    def full_run(self, *args):
        proc = subprocess.run(["/bin/sh", os.path.join(self.app, "ios/Tools/nightly_ui_tests.sh"), *args], env=self.env,
                              capture_output=True, text=True, timeout=240)
        return proc.returncode, proc.stdout + proc.stderr

    def put_result(self, word, commit):
        folder = os.path.join(self.home, "runs", "2026-11-22-000000")
        os.makedirs(folder)
        with open(os.path.join(folder, "result"), "w") as f:
            f.write(f"{word} {commit}\n")

    def newest(self):
        return self.git(self.app, "rev-parse", "origin/main").strip()

    def runs(self):
        return sorted(os.listdir(os.path.join(self.home, "runs")))

    def test_a_commit_with_a_failed_result_is_skipped_and_writes_nothing(self):
        self.put_result("failed", self.newest())
        status, out = self.full_run()
        self.assertEqual(status, 0, out)
        self.assertIn("already has a nightly result", out)
        self.assertEqual(self.runs(), ["2026-11-22-000000"])
        self.assertEqual(self.marks_seen(), [], "a stage ran")

    def test_a_commit_with_a_passed_result_is_skipped(self):
        self.put_result("passed", self.newest())
        status, out = self.full_run()
        self.assertEqual(status, 0, out)
        self.assertEqual(self.runs(), ["2026-11-22-000000"])

    def test_a_newer_commit_than_the_result_runs(self):
        self.put_result("passed", "0" * 40)
        self.full_run()
        self.assertEqual(len(self.runs()), 2)

    def test_a_ref_or_only_trial_of_a_tested_commit_never_skips(self):
        self.put_result("passed", self.newest())
        # A run folder is named by the second it started in, so each run's folder is renamed to keep the next one apart.
        for n, args in enumerate((["--ref", "origin/main", "--only", "tsan"], ["--only", "tsan"]), start=1):
            self.full_run(*args)
            self.assertEqual(len(self.runs()), n + 1, f"{args} skipped")
            for name in self.runs():
                if name != "2026-11-22-000000" and not name.startswith("kept-"):
                    os.rename(os.path.join(self.home, "runs", name), os.path.join(self.home, "runs", f"kept-{n}"))

    def test_the_start_a_removed_launchd_job_made_is_refused_and_writes_nothing(self):
        # PL-61, the captain's choice "never on a schedule": a Mac whose job was not turned off starts no run.
        status, out = self.full_run("--scheduled")
        self.assertEqual(status, 2, out)
        self.assertFalse(os.path.exists(os.path.join(self.home, "runs")), "a run was made")
        self.assertEqual(self.marks_seen(), [], "a stage ran")

    def test_again_runs_the_tested_commit_anyway(self):
        self.put_result("passed", self.newest())
        self.full_run("--again")
        self.assertEqual(len(self.runs()), 2)


class FastForwardsItsClone(ScratchCheckouts):
    """Intent (PLS-684, issue #716): a full run uses the scripts of its own clone against the newest main, so a Mac whose clone
    nobody updated ran the script of an older commit (one behind main on the first trial). Before it starts, a full run fast-forwards
    that clone, only when it is clean, on main and no run holds the lock; a trial never moves it."""

    only = "tsan"
    full_run = SkipsATestedVersion.full_run
    put_result = SkipsATestedVersion.put_result
    runs = SkipsATestedVersion.runs

    def advance_origin(self, files=None):
        """A new commit on origin's main, made from a second clone so this run's clone stays where it was; returns its id."""
        other = os.path.join(self.tmp.name, "other")
        self.git(self.tmp.name, "clone", "--quiet", os.path.join(self.tmp.name, "app-origin.git"), other)
        for path, change in (files or {"ios/NEW.txt": lambda old: "new\n"}).items():
            full = os.path.join(other, path)
            os.makedirs(os.path.dirname(full), exist_ok=True)
            old = read(full) if os.path.exists(full) else ""
            write(full, change(old))
        self.git(other, "add", "-A")
        self.git(other, "commit", "--quiet", "-m", "a newer main")
        self.git(other, "push", "--quiet", "origin", "main")
        return self.git(other, "rev-parse", "HEAD").strip()

    def head(self):
        return self.git(self.app, "rev-parse", "HEAD").strip()

    def check_after_new_commit(self, *args):
        """A full run with a newer main whose result is already there, so it ends once it has looked."""
        before = self.head()
        newer = self.advance_origin()
        self.put_result("passed", newer)
        status, out = self.full_run(*args)
        self.assertEqual(status, 0, out)
        return before, newer, out

    def test_a_clean_clone_on_main_follows_origin(self):
        before, newer, out = self.check_after_new_commit()
        self.assertNotEqual(before, newer)
        self.assertEqual(self.head(), newer, out)
        self.assertEqual(self.runs(), ["2026-11-22-000000"], "the check wrote a run of its own")

    def test_a_clone_with_work_in_it_stays_where_it_is(self):
        write(os.path.join(self.app, "notes.txt"), "mine\n")
        before, newer, out = self.check_after_new_commit()
        self.assertEqual(self.head(), before, out)

    def test_a_clone_on_another_branch_stays_where_it_is(self):
        self.git(self.app, "checkout", "--quiet", "-b", "work")
        before, newer, out = self.check_after_new_commit()
        self.assertEqual(self.head(), before, out)

    def test_a_clone_stays_while_a_run_holds_the_lock(self):
        os.makedirs(os.path.join(self.home, "lock"))
        write(os.path.join(self.home, "lock", "pid"), f"{os.getpid()}\n")    # this test's own process: alive
        before, newer, out = self.check_after_new_commit()
        self.assertEqual(self.head(), before, out)

    def test_a_clone_follows_origin_when_the_lock_is_a_dead_runs(self):
        os.makedirs(os.path.join(self.home, "lock"))
        write(os.path.join(self.home, "lock", "pid"), "999999\n")
        before, newer, out = self.check_after_new_commit()
        self.assertEqual(self.head(), newer, out)

    def test_a_trial_never_moves_the_clone(self):
        before = self.head()
        newer = self.advance_origin()
        status, out = self.full_run("--only", "tsan")
        self.assertEqual(self.head(), before, out)

    def test_a_check_that_could_not_fast_forward_still_runs(self):
        self.advance_origin()
        self.put_result("passed", self.head())    # origin cannot be read, so the newest main is the one last fetched
        self.git(self.app, "remote", "set-url", "origin", "/nonexistent/origin.git")
        status, out = self.full_run()
        self.assertEqual(status, 0, out)
        self.assertEqual(self.runs(), ["2026-11-22-000000"])

    def test_when_the_tools_changed_the_check_starts_again_from_the_new_script_once(self):
        marker = 'echo "the script of the newer main ran" >&2\n'
        newer = self.advance_origin({"ios/Tools/nightly_ui_tests.sh": lambda old: old.replace("set -u\n", "set -u\n" + marker, 1)})
        self.put_result("passed", newer)
        status, out = self.full_run()
        self.assertEqual(status, 0, out)
        self.assertEqual(self.head(), newer)
        self.assertEqual(out.count("the script of the newer main ran"), 1, out)


class PassingRunCleansUp(ScratchCheckouts):
    """A run of --only tsan where every stage passes."""

    def assert_passed_and_cleaned_up(self, status, out):
        runs = os.listdir(os.path.join(self.home, "runs"))
        self.assertEqual(len(runs), 1)
        run = os.path.join(self.home, "runs", runs[0])
        with open(os.path.join(run, "stages.tsv")) as f:
            rows = [line.split("\t")[:2] for line in f.read().splitlines()]
        self.assertEqual(rows, [["App unit tests, Thread Sanitizer", "passed"], ["Chart fit on every song, no sanitizer", "passed"],
                                ["Server tests, Thread Sanitizer", "passed"]], "the run recorded other rows than its three stages")
        with open(os.path.join(run, "summary.md")) as f:
            self.assertTrue(f.read().startswith("Nightly passed"))
        self.assertEqual(status, 0, out)
        with open(self.devices) as f:
            self.assertEqual(f.read(), DEVICE_BASE, "a clone of this run is still there")
        for clone in (self.app, self.backend):
            listed = [l for l in self.git(clone, "worktree", "list", "--porcelain").splitlines() if l.startswith("worktree ")]
            self.assertEqual(len(listed), 1, f"a checkout of this run is still registered in {clone}: {listed}")
        self.assertEqual(sorted(os.listdir(self.home)), ["runs"], "a checkout or the lock is still in the nightly folder")

    def test_cleanup_stopping_the_total_limit_timer_never_fires_it(self):
        status, out = self.finish(self.start(dict(self.env, PL_SLOW_PKILL="1")))
        self.assert_passed_and_cleaned_up(status, out)

    def test_a_signal_while_cleanup_runs_does_not_cut_it_short(self):
        proc = self.start(dict(self.env, PL_SLOW_DELETE="1"))
        deadline = time.monotonic() + 30
        while time.monotonic() < deadline and proc.poll() is None:
            with open(self.marks) as f:
                if "deleting" in f.read():
                    break
            time.sleep(0.1)
        else:
            self.fail("cleanup never deleted the run's clone")
        os.kill(proc.pid, signal.SIGTERM)    # the script alone, as the total-limit timer's kill $$ does
        status, out = self.finish(proc)
        self.assert_passed_and_cleaned_up(status, out)


# --- Issue #182: phase D runs in the background while phase C runs ---
# The build and phases A, B and E pass at once, with the lines real runs end with. D says the member waits, as the real phase does,
# and C and D then work on until something stops them.
JOURNEY_XCODEBUILD = """#!/bin/sh
p=${TEST_RUNNER_PL_JOURNEY_PHASE:-build}
echo "$p started" >> "$PL_MARKS"
case $p in
  build) echo '** TEST BUILD SUCCEEDED **'; exit 0 ;;
  A|B|E) echo '** TEST EXECUTE SUCCEEDED **'; exit 0 ;;
esac
[ "$p" = D ] && touch "$TEST_RUNNER_PL_JOURNEY_DIR/member-waiting"
i=0; while [ $i -lt 60 ]; do sleep 1; i=$((i+1)); done
"""
# The local server: the run's command with the address the real script hands it (from a real nightly run's log).
LOCAL_SERVER = '#!/bin/sh\nexport TEST_RUNNER_PL_SYNC_SERVER=http://127.0.0.1:61786\n"$@"\n'
with open(os.path.join(TOOLS, "..", "PraiseLineupUITests", "TwoDeviceJourney.swift")) as journey_source:
    JOURNEY_SOURCE = journey_source.read()


class StoppedJourney(ScratchCheckouts):
    """A run of --only journey stopped while phase C runs and phase D waits in the background."""
    only = "journey"
    xcodebuild = JOURNEY_XCODEBUILD
    app_files = {"ios/Tools/with_local_server.sh": LOCAL_SERVER,
                 "ios/PraiseLineupUITests/TwoDeviceJourney.swift": JOURNEY_SOURCE}

    def test_a_stop_during_phase_c_ends_phase_d_with_the_run(self):
        # D's watchdog must not run out before the stop: on a Mac at a load average of 800, C started more than 6 seconds after D.
        limit = 20
        proc = self.start(dict(self.env, PL_NIGHTLY_STAGE_LIMIT=str(limit)))
        wait_for_mark(self, self.marks, "C started", proc)
        os.kill(proc.pid, signal.SIGTERM)    # the script alone, as the total-limit timer's kill $$ does
        self.finish(proc)
        time.sleep(limit + 1)    # past the deadline of D's watchdog, which started before C
        journey = os.path.join(self.home, "runs", os.listdir(os.path.join(self.home, "runs"))[0], "journey")
        for phase in ("C", "D"):
            with open(os.path.join(journey, phase + ".log")) as f:
                self.assertNotIn("stopped after", f.read(), f"phase {phase}'s watchdog outlived the run and wrote into its log")
            # A watchdog leaves its line beside the log until its stage has ended.
            self.assertFalse(os.path.exists(os.path.join(journey, phase + ".log.stopped")), f"phase {phase}'s watchdog outlived the run")
        self.assertEqual(left_of_run(proc.pid), [], "a process of the run outlived it")


# --- Issue #596: the UI stages (side by side here), after the short stages, inside the run's total limit ---
# xcrun as SIMCTL, but xcresulttool answers only for a result bundle that is there, as the real one does: a stage stopped before
# its end left none on 19 November 2026 ("no test result (xcodebuild exit 143)").
XCRUN_BUNDLES = """#!/bin/sh
if [ "$1" = xcresulttool ]; then
  p=""; prev=""
  for a; do [ "$prev" = --path ] && p=$a; prev=$a; done
  [ -e "$p" ] || exit 1
fi
exec "$(dirname "$0")/xcrun-devices" "$@"
"""
# xcodebuild by stage, read from -resultBundlePath: the build and the live sync tests pass at once and leave a result bundle, the
# build its derived data too. A UI stage marks its start and, with PL_NIGHTLY_UI_LANES=together, waits until both have started, 20 seconds
# at most, so it ends before the other starts only when the two run one after the other; then it works on for PL_UI_WORKS_FOR seconds, if set,
# or for a local server pass PL_UI_SERVER_WORKS_FOR seconds when that is set.
# Stopped, it writes "** BUILD INTERRUPTED **" last, as the real xcodebuild did on 19 November 2026.
STAGE_XCODEBUILD = """#!/bin/sh
bundle=""; dd=""; prev=""
for a; do
  [ "$prev" = -resultBundlePath ] && bundle=$a
  [ "$prev" = -derivedDataPath ] && dd=$a
  prev=$a
done
stage=$(basename "$bundle" .xcresult)
echo "$stage started" >> "$PL_MARKS"
case $stage in
  build) mkdir -p "$dd/Build/Products" "$bundle"; echo '** TEST BUILD SUCCEEDED **'; exit 0 ;;
  ui-*) echo "$stage args: $*" >> "$PL_MARKS"
    echo "$stage shots: ${TEST_RUNNER_PL_SHOTS_BASELINES:-none}" >> "$PL_MARKS"
    echo "$stage env: $TEST_RUNNER_PL_OWNER_ID $TEST_RUNNER_PL_SLOW_RULES $TEST_RUNNER_PL_SYNC_SERVER $TEST_RUNNER_PL_LINEUP_SERVER $TEST_RUNNER_PL_SHARE_PAGE_URL" >> "$PL_MARKS" ;;
  *) mkdir -p "$bundle"; echo '** TEST EXECUTE SUCCEEDED **'; exit 0 ;;
esac
trap 'echo "$stage got TERM" >> "$PL_MARKS"; echo "** BUILD INTERRUPTED **"; exit 143' TERM
for i in $(seq 1 60); do nc -z 127.0.0.1 "${TEST_RUNNER_PL_LINEUP_SERVER##*:}" && nc -z 127.0.0.1 "$(echo "$TEST_RUNNER_PL_SHARE_PAGE_URL" | sed 's#.*:\\([0-9]*\\)/.*#\\1#')" && echo "$stage proxy and share page listening" >> "$PL_MARKS" && break; sleep 0.5; done
i=0
while [ "${PL_NIGHTLY_UI_LANES:-}" = together ] && [ $i -lt 200 ] && ! { grep -q "ui-iphone started" "$PL_MARKS" && grep -q "ui-ipad started" "$PL_MARKS"; }; do sleep 0.1; i=$((i+1)); done
works=${PL_UI_WORKS_FOR:-0}
case $stage in *-server) works=${PL_UI_SERVER_WORKS_FOR:-$works} ;; esac
j=0; while [ $j -lt "$works" ]; do sleep 1; j=$((j+1)); done
mkdir -p "$bundle"
echo "$stage ended" >> "$PL_MARKS"
echo '** TEST EXECUTE SUCCEEDED **'
"""
UI_ROWS = ["UI suites, iPhone 18 Pro", "UI suites, iPhone 18 Pro, local server suites",
           "UI suites, iPad Pro 11-inch", "UI suites, iPad Pro 11-inch, local server suites"]


class UIStagesSideBySide(ScratchCheckouts):
    """A run of the UI stages with stand-ins that mark when each stage starts and ends."""
    only = "phones ipad"
    xcodebuild = STAGE_XCODEBUILD
    xcrun = XCRUN_BUNDLES
    app_files = {"ios/Tools/with_local_server.sh": LOCAL_SERVER}

    def setUp(self):
        super().setUp()
        self.env.update(PL_NIGHTLY_UI_WORKERS="2", PL_NIGHTLY_UI_LANES="together")    # UIStagesOneWorker and test_nightly_ui_lanes.py run the defaults

    def assert_nothing_left(self, proc):
        time.sleep(2)    # a stopped stand-in notes its TERM and ends within a second
        self.assertEqual(left_of_run(proc.pid), [], "a process of the run outlived it")
        with open(self.devices) as f:
            self.assertEqual(f.read(), DEVICE_BASE, "a clone of this run is still there")


class UIStagesOneWorker(UIStagesSideBySide):
    """Intent (PLS-684, issue #716): by default each UI stage is one simulator in one pass, so, side by side, an iPhone and an iPad run at once
    and no more than two simulators are in use; on the 24 GB Mac four sat at the warning level of memory for hours."""

    def setUp(self):
        super().setUp()
        del self.env["PL_NIGHTLY_UI_WORKERS"]

    def ui_args(self, key):
        return [m for m in self.marks_seen() if m.startswith(f"ui-{key} args: ")]

    def test_each_ui_stage_is_one_serial_pass_and_the_two_run_side_by_side(self):
        status, out = self.finish(self.start(self.env))
        self.assertEqual([r[:2] for r in self.stages()], [[UI_ROWS[0], "passed"], [UI_ROWS[2], "passed"]], out)
        for key in ("iphone", "ipad"):
            [args] = self.ui_args(key)
            self.assertIn("-parallel-testing-enabled NO", args)
            self.assertNotIn("-parallel-testing-worker-count", args)
            self.assertNotIn("-skip-testing:PraiseLineupUITests/FirstRunUITests", args, "the server suites run in the one pass")
            self.assertIn("-skip-testing:PraiseLineupUITests/PerformanceUITests", args, "the speed stage measures them on a quiet Mac")
        marks = self.marks_seen()
        self.assertLess(max(marks.index("ui-iphone started"), marks.index("ui-ipad started")),
                        min(marks.index("ui-iphone ended"), marks.index("ui-ipad ended")), marks)
        self.assertEqual(status, 0, out)

    def test_the_ui_stages_get_the_slow_proxy_the_owner_id_and_the_share_page(self):
        status, out = self.finish(proc := self.start(self.env))  # PLS-835: the 12 never-run tests skip without these settings
        marks = self.marks_seen(); envs = [m.split(" env: ")[1].split(" ") for m in marks if " env: " in m]
        for key in ("iphone", "ipad"):
            [env] = [m for m in marks if m.startswith(f"ui-{key} env: ")]
            owner, rules, sync, lineup, share = env.split(" env: ")[1].split(" ")
            self.assertRegex(owner, r"^nightly-owner-\d+-\d+$", out)
            self.assertTrue(sync != lineup and "slow-rules" in rules and share.endswith(".html"), env)
            self.assertIn(f"ui-{key} proxy and share page listening", marks)
        self.assertEqual(len({e[i] for e in envs for i in (1, 3)}), 4, "each stage has its own rules file and proxy, not one shared")
        self.assertEqual(status, 0, out); self.assert_nothing_left(proc)

    def test_more_workers_make_the_two_pass_shape(self):
        status, out = self.finish(self.start(dict(self.env, PL_NIGHTLY_UI_WORKERS="3")))
        self.assertEqual([r[:2] for r in self.stages()], [[row, "passed"] for row in UI_ROWS], out)
        [args] = self.ui_args("iphone")
        self.assertIn("-parallel-testing-enabled YES -parallel-testing-worker-count 3", args)
        self.assertEqual(status, 0, out)

    def test_a_worker_count_that_is_not_a_number_is_refused(self):
        for bad in ("0", "two", "-1"):
            status, out = self.finish(self.start(dict(self.env, PL_NIGHTLY_UI_WORKERS=bad)))
            self.assertEqual(status, 2, (bad, out))
            self.assertIn("PL_NIGHTLY_UI_WORKERS", out)


class UIClonesStartWithAStoredLook(UIStagesSideBySide):
    """A clone that starts with no stored look ignores a UI test's switch to dark until it starts again, so the light and dark UI
    tests failed on every full run's new clones; the iPhone's base and the iPad's are never booted and hold none."""

    def setUp(self):
        super().setUp()
        self.env.update(HOME=os.path.join(self.tmp.name, "home"), PL_SCRATCH_HOME="1")

    def test_each_ui_stage_boots_a_clone_with_a_stored_look(self):
        status, out = self.finish(self.start(self.env))
        self.assertEqual(status, 0, out)
        marks = self.marks_seen()
        for stage in ("iphone", "ipad"):
            [args] = [m for m in marks if m.startswith(f"ui-{stage} args: ")]
            clone = re.search(r",id=([0-9A-F-]+)", args)[1]
            stored = os.path.join(self.env["HOME"], "Library/Developer/CoreSimulator/Devices", clone,
                                  "data/Library/Preferences/com.apple.uikitservices.userInterfaceStyleMode.plist")
            self.assertTrue(os.path.isfile(stored), f"the {stage}'s clone has no stored look")


class RunsKeepTheirFolderSmall(UIStagesSideBySide):
    """Intent (PLS-684, issue #716): a run keeps 2.5 to 3.6 GB of derived data that nothing deleted, and the Mac that runs it each
    night has 264 GB. A run deletes its derived data, the iPad's copy included, when it ends by any route; the next run deletes what
    a killed one left; a run older than 14 days keeps only its result and summary, which release.py upload and the captain read."""

    def setUp(self):
        super().setUp()
        del self.env["PL_NIGHTLY_UI_WORKERS"]

    def make_run(self, name, *files):
        folder = os.path.join(self.home, "runs", name)
        for f in files:
            os.makedirs(os.path.dirname(os.path.join(folder, f)), exist_ok=True)
            write(os.path.join(folder, f), "x\n")
        return folder

    def test_a_passing_run_keeps_its_results_and_deletes_its_builds(self):
        status, out = self.finish(self.start(self.env))
        self.assertEqual(status, 0, out)
        kept = os.listdir(self.run_folder())
        for name in ("ui-iphone.xcresult", "ui-ipad.xcresult", "summary.md", "stages.tsv", "ui-iphone.log"):
            self.assertIn(name, kept)
        self.assertEqual([n for n in kept if n.startswith("DerivedData")], [], "a build of the run is still there")

    def test_a_stopped_run_deletes_its_builds_too(self):
        proc = self.start(dict(self.env, PL_UI_WORKS_FOR="60"))
        wait_for_mark(self, self.marks, "ui-iphone started", proc)
        wait_for_mark(self, self.marks, "ui-ipad started", proc)
        self.assertTrue(os.path.isdir(os.path.join(self.run_folder(), "DerivedData-ipad")))
        os.kill(proc.pid, signal.SIGTERM)
        self.finish(proc, timeout=180)
        self.assertEqual([n for n in os.listdir(self.run_folder()) if n.startswith("DerivedData")], [])
        self.assertIn("summary.md", os.listdir(self.run_folder()))

    def test_the_next_run_deletes_the_builds_a_killed_run_left_and_old_runs_keep_two_files(self):
        today = time.strftime("%Y-%m-%d")
        old = self.make_run("2026-10-01-023000", "result", "summary.md", "run.log", "ui-iphone.xcresult/Info.plist", "DerivedData/Build/x",
                            "stages.tsv")
        killed = self.make_run(f"{today}-010000", "result", "summary.md", "run.log", "DerivedData/Build/x", "DerivedDataSpeed/Build/x",
                               "DerivedData-ipad/Build/x", "ui-iphone.xcresult/Info.plist")
        self.only = "tsan"
        status, out = self.finish(self.start(self.env))
        self.assertEqual(status, 0, out)
        self.assertEqual(sorted(os.listdir(old)), ["result", "summary.md"], "an old run keeps only its result and summary")
        self.assertEqual(sorted(os.listdir(killed)), ["result", "run.log", "summary.md", "ui-iphone.xcresult"],
                         "a recent run keeps its results and logs but not its builds")

    def test_the_days_an_old_run_keeps_its_files_can_be_set(self):
        recent = self.make_run("2026-11-20-023000", "result", "summary.md", "run.log")
        self.only = "tsan"
        status, out = self.finish(self.start(dict(self.env, PL_NIGHTLY_KEEP_DAYS="100000")))
        self.assertEqual(status, 0, out)
        self.assertEqual(sorted(os.listdir(recent)), ["result", "run.log", "summary.md"])


class ShortStagesFirst(UIStagesSideBySide):
    only = "live tsan phones ipad"
    app_files = dict(UIStagesSideBySide.app_files,
                     **{"ios/Tools/tsan_unit_tests.sh": APP_TSAN + 'echo "tsan-app ended" >> "$PL_MARKS"\n'})

    def test_the_short_stages_run_first_and_the_ui_stages_side_by_side(self):
        status, out = self.finish(self.start(self.env))
        self.assertEqual([r[:2] for r in self.stages()],
                         [["Live sync tests, iPhone 18 Pro", "passed"], ["App unit tests, Thread Sanitizer", "passed"],
                          ["Chart fit on every song, no sanitizer", "passed"], ["Server tests, Thread Sanitizer", "passed"], *[[row, "passed"] for row in UI_ROWS]], out)
        self.assertEqual(status, 0, out)
        marks = self.marks_seen()
        first_ui = min(marks.index("ui-iphone started"), marks.index("ui-ipad started"))
        self.assertLess(marks.index("live-sync started"), first_ui, marks)
        self.assertLess(marks.index("tsan-app ended"), first_ui, marks)
        both_started = max(marks.index("ui-iphone started"), marks.index("ui-ipad started"))
        self.assertLess(both_started, min(marks.index("ui-iphone ended"), marks.index("ui-ipad ended")),
                        f"one UI stage ended before the other started: {marks}")


class StoppedUIStages(UIStagesSideBySide):
    def test_a_stop_while_both_run_records_both_and_ends_them(self):
        proc = self.start(dict(self.env, PL_UI_WORKS_FOR="60"))
        wait_for_mark(self, self.marks, "ui-iphone started", proc)
        wait_for_mark(self, self.marks, "ui-ipad started", proc)
        os.kill(proc.pid, signal.SIGTERM)    # the script alone, as the total-limit timer's kill $$ does
        # 60 seconds was not enough for the stopped run's cleanup on a Mac at a load average of 850.
        status, out = self.finish(proc, timeout=180)
        self.assertNotEqual(status, 0)
        rows = self.stages()
        # A stop in the first pass leaves no row of the lane's own, so it is one row for each lane, not the four of a full night.
        self.assertEqual([r[:2] for r in rows], [[UI_ROWS[0], "failed"], [UI_ROWS[2], "failed"]], out)
        self.assertEqual([r[5] for r in rows], ["stopped by SIGTERM while it ran; see ui-iphone.log",
                                                "stopped by SIGTERM while it ran; see ui-ipad.log"])
        marks = self.marks_seen()
        self.assertIn("ui-iphone got TERM", marks)
        self.assertIn("ui-ipad got TERM", marks)
        self.assert_nothing_left(proc)

    def test_a_stop_in_the_local_server_pass_records_it_as_failed(self):
        proc = self.start(dict(self.env, PL_UI_SERVER_WORKS_FOR="60"))
        wait_for_mark(self, self.marks, "ui-iphone-server started", proc)
        wait_for_mark(self, self.marks, "ui-ipad-server started", proc)
        os.kill(proc.pid, signal.SIGTERM)    # the script alone, not its process group
        status, out = self.finish(proc, timeout=180)
        self.assertNotEqual(status, 0)
        rows = self.stages()
        self.assertEqual([r[:2] for r in rows], [[UI_ROWS[0], "passed"], [UI_ROWS[1], "failed"],
                                                 [UI_ROWS[2], "passed"], [UI_ROWS[3], "failed"]], out)
        self.assertEqual([rows[1][5], rows[3][5]], ["stopped by SIGTERM while it ran; see ui-iphone-server.log",
                                                    "stopped by SIGTERM while it ran; see ui-ipad-server.log"])
        self.assertEqual(summary_cli("overall", os.path.join(self.run_folder(), "stages.tsv")).strip(), "failed")
        self.assert_nothing_left(proc)

    def test_the_stages_stop_in_time_for_the_run_to_end_inside_its_total_limit(self):
        # The deadline falls 45 seconds after the start: the scratch checkouts and clones before the UI stages took 14 seconds on a
        # Mac at a load average of 800, and the stand-in UI stages work on for 60 seconds after both have started. The summary and
        # cleanup after the deadline take about 4 seconds, but once took more than 45 at a load average of 650, so the reserve is 105.
        total, reserve = 150, 105
        started = time.monotonic()
        proc = self.start(dict(self.env, PL_UI_WORKS_FOR="60", PL_NIGHTLY_TOTAL_LIMIT=str(total),
                               PL_NIGHTLY_END_RESERVE=str(reserve)))
        status, out = self.finish(proc, timeout=total + 30)
        self.assertLess(time.monotonic() - started, total, "the run did not end before its total limit")
        rows = self.stages()
        self.assertEqual([r[:2] for r in rows], [[row, "failed"] for row in UI_ROWS], out)
        for r in rows:
            self.assertIn("the stage hit its time limit and was stopped", r[5])
        # The first pass of each lane was stopped by the deadline; its second pass then had no time left to start.
        for r in (rows[0], rows[2]):
            self.assertIn("the time that was left before the run's total limit", r[5])
        for r in (rows[1], rows[3]):
            self.assertIn("no time was left before the run's total limit", r[5])
        # The stage's log ends with the line that says why it stopped, after what the stopped xcodebuild wrote last.
        for key in ("iphone", "ipad"):
            with open(os.path.join(self.run_folder(), f"ui-{key}.log")) as f:
                lines = f.read().splitlines()
            self.assertEqual(lines[-2], "** BUILD INTERRUPTED **", lines)
            self.assertRegex(lines[-1], r"^stopped after \d+ seconds, the time that was left before the run's total limit$")
        self.assertNotEqual(status, 0)
        self.assert_nothing_left(proc)


class UIStagesUntilTheDeadline(UIStagesSideBySide):
    def test_the_ui_stages_run_past_the_stage_limit_and_pass(self):
        # On 20 November 2026 the 9000-second stage limit stopped both UI stages with 184 and 171 of their 227 tests done, and the
        # run ended with more than 2 hours 40 minutes of its 6 hours unused. The stand-in UI stages work on for 20 seconds after both
        # have started, twice the stage limit here.
        proc = self.start(dict(self.env, PL_NIGHTLY_STAGE_LIMIT="10", PL_UI_WORKS_FOR="20"))
        status, out = self.finish(proc, timeout=240)
        rows = self.stages()
        self.assertEqual([r[:2] for r in rows], [[row, "passed"] for row in UI_ROWS], out)
        for key in ("iphone", "ipad"):
            with open(os.path.join(self.run_folder(), f"ui-{key}.log")) as f:
                self.assertNotIn("stopped after", f.read(), f"the {key} UI stage was stopped")
        self.assertEqual(status, 0, out)


# The build and every stage pass at once and leave a result bundle; journey phase D says the member waits, as the real phase does,
# and a UI stage notes each of the journey's settings it was started with.
JOURNEY_THEN_UI_XCODEBUILD = """#!/bin/sh
bundle=""; dd=""; prev=""
for a; do
  [ "$prev" = -resultBundlePath ] && bundle=$a
  [ "$prev" = -derivedDataPath ] && dd=$a
  prev=$a
done
stage=$(basename "$bundle" .xcresult)
echo "$stage started" >> "$PL_MARKS"
case $stage in
  build) mkdir -p "$dd/Build/Products" "$bundle"; echo '** TEST BUILD SUCCEEDED **'; exit 0 ;;
  D) touch "$TEST_RUNNER_PL_JOURNEY_DIR/member-waiting" ;;
  ui-*) env | grep -E '^TEST_RUNNER_PL_(JOURNEY_(PHASE|DIR|RUN)|SHOTS_DIR)=' | sed "s/^/$stage saw /" >> "$PL_MARKS" ;;
esac
mkdir -p "$bundle"
echo '** TEST EXECUTE SUCCEEDED **'
"""


class UIStagesAfterTheJourney(UIStagesSideBySide):
    only = "journey phones ipad"
    xcodebuild = JOURNEY_THEN_UI_XCODEBUILD
    app_files = dict(UIStagesSideBySide.app_files, **{"ios/PraiseLineupUITests/TwoDeviceJourney.swift": JOURNEY_SOURCE})

    def test_the_ui_stages_run_without_the_journeys_settings(self):
        status, out = self.finish(self.start(self.env))
        rows = [r[:2] for r in self.stages()]
        self.assertEqual(rows[-4:], [[row, "passed"] for row in UI_ROWS], out)
        self.assertTrue(all(r[1] == "passed" for r in rows), out)
        marks = self.marks_seen()
        self.assertIn("E started", marks)
        self.assertEqual([m for m in marks if " saw " in m], [], "a UI stage ran with the journey's settings")
        self.assertEqual(status, 0, out)


# --- Issue #795: a stage's clones are shut down when the stage ends ---
# The labels of this run's booted clones (the last word of "PL-nightly run <pid> <label>"), sorted, each followed by a space.
BOOTED = """$(xcrun-devices simctl list devices | sed -n 's/^ *PL-nightly run [0-9]* \\([a-z]*\\) ([0-9A-F-]*) (Booted) $/\\1/p' | sort | tr '\\n' ' ')"""
# xcodebuild by stage, read from -resultBundlePath, that notes which of the run's clones are booted as it starts, then boots its
# destination for a test action and leaves it booted when it ends, as the real one does; a build boots nothing. Every stage passes at
# once and leaves a result bundle, and journey phase D says the member waits, as the real phase does. The iPhone's UI stage ends once
# the iPad's has started (only under PL_NIGHTLY_UI_LANES=together; by default it ends at once); the iPad's then waits for the iPhone's clone to be shut down, ten seconds at most, and notes what is booted.
BOOTING_XCODEBUILD = """#!/bin/sh
bundle=""; dd=""; udid=""; action=""; prev=""
for a; do
  case $prev in
    -resultBundlePath) bundle=$a ;;
    -derivedDataPath) dd=$a ;;
    -destination) udid=${a##*id=} ;;
  esac
  case $a in build-for-testing|test-without-building) action=$a ;; esac
  prev=$a
done
stage=$(basename "$bundle" .xcresult)
echo "$stage started, booted: BOOTED" >> "$PL_MARKS"
[ "$action" = test-without-building ] && xcrun-devices simctl boot "$udid"
case $stage in
  build|speed-tabs-build) mkdir -p "$dd/Build/Products" "$bundle"; echo '** TEST BUILD SUCCEEDED **'; exit 0 ;;
  D) touch "$TEST_RUNNER_PL_JOURNEY_DIR/member-waiting" ;;
  ui-iphone) i=0; while [ "${PL_NIGHTLY_UI_LANES:-}" = together ] && [ $i -lt 200 ] && ! grep -q '^ui-ipad started' "$PL_MARKS"; do sleep 0.1; i=$((i+1)); done ;;
  ui-ipad)
    i=0; while [ $i -lt 200 ] && ! grep -qx 'ui-iphone ended' "$PL_MARKS"; do sleep 0.1; i=$((i+1)); done
    i=0; while [ $i -lt 100 ] && case "BOOTED" in *iphone*) true ;; *) false ;; esac; do sleep 0.1; i=$((i+1)); done
    echo "ui-ipad after the iPhone's stage ended, booted: BOOTED" >> "$PL_MARKS" ;;
esac
mkdir -p "$bundle"
echo "$stage ended" >> "$PL_MARKS"
echo '** TEST EXECUTE SUCCEEDED **'
""".replace("BOOTED", BOOTED)
# The app's Thread Sanitizer script, which runs on a simulator copy of its own (gate_unit_tests.sh), notes the run's booted clones too.
APP_TSAN_NOTING_BOOTED = APP_TSAN.replace("#!/bin/sh\n", f'#!/bin/sh\necho "tsan-app started, booted: {BOOTED}" >> "$PL_MARKS"\n', 1)
# speed_baseline.py check's row for a passing speed stage; the speed numbers are not what this test reads.
SPEED_CHECK = ("#!/usr/bin/env python3\nprint('Speed: launch, memory, stage opening, tab switches, Library at 2,000 and 5,000 songs"
               "\\tpassed\\t10\\t0\\t0\\t')\n")


class EachStageShutsItsClonesDown(ScratchCheckouts):
    """Intent (issue #795): a nightly run keeps booted only the clones of the stages running at that moment, so the 24 GB Mac that runs
    it holds two booted simulators at most (the journey's leader and member, or the iPhone and iPad UI stages side by side, where the run holds two clones at once). xcodebuild
    leaves the simulator it tested on booted, and the run shut its clones down only in its final cleanup: during the speed stage of a
    scheduled run five were booted (live sync, leader, member, speed, tab switches) and memory reached the warning level."""
    only = "live journey speed tsan phones ipad"
    maxDiff = None
    xcodebuild = BOOTING_XCODEBUILD
    xcrun = XCRUN_BUNDLES
    app_files = {"ios/Tools/with_local_server.sh": LOCAL_SERVER, "ios/Tools/tsan_unit_tests.sh": APP_TSAN_NOTING_BOOTED,
                 "ios/Tools/speed_baseline.py": SPEED_CHECK, "ios/PraiseLineupUITests/TwoDeviceJourney.swift": JOURNEY_SOURCE}

    def booted_at(self):
        """{what was happening: the labels of the clones booted then}, from the stand-ins' notes."""
        return {m.split(", booted: ")[0]: m.split(", booted: ")[1].split() for m in self.marks_seen() if ", booted: " in m}

    def test_only_the_running_stages_clones_are_booted(self):
        status, out = self.finish(self.start(dict(self.env, PL_NIGHTLY_UI_LANES="together")), timeout=180)
        booted = self.booted_at()
        # The journey keeps its two clones booted from phase to phase, A and C on the leader's, B and D on the member's; E is the leader's.
        # Each speed clone is booted, and settles, before its tests start, and the Release clone only once its build is done.
        # A clone whose app is removed before its first launch is booted for that, so it shows as booted when that launch starts.
        expected = {"build started": [], "live-sync started": ["live"], "A started": ["leader"], "B started": ["leader", "member"], "D started": ["leader", "member"],
                    "C started": ["leader", "member"], "E started": ["leader"], "speed started": ["speed"], "speed-tabs-build started": [],
                    "speed-tabs started": ["speedtabs"], "tsan-app started": [], "chart-fit started": ["chartfit"]}
        self.assertEqual({k: booted.get(k) for k in expected}, expected, out)
        for start in ("ui-iphone started", "ui-ipad started"):  # issue #1053: both UI clones boot and settle before either stage starts
            self.assertEqual(booted[start], ["ipad", "iphone"], f"at {start} an earlier stage's clone was booted, or a UI clone was not")
        self.assertEqual(booted["ui-ipad after the iPhone's stage ended"], ["ipad"],
                         "the iPhone's UI stage left its clone booted while the iPad's ran on")
        self.assertEqual(status, 0, out)


    def test_each_clone_has_the_app_removed_before_its_first_launch(self):
        # Issue #1297: a leftover of an earlier run on a clone's base can make iOS open the app in the place of a test's launch.
        status, out = self.finish(self.start(self.env), timeout=180)
        marks = self.marks_seen()
        first_launches = {"live": "live-sync", "leader": "A", "member": "B", "speed": "speed", "speedtabs": "speed-tabs",
                          "chartfit": "chart-fit", "iphone": "ui-iphone", "ipad": "ui-ipad"}
        for clone, stage in first_launches.items():
            with self.subTest(clone=clone):
                started = next(i for i, mark in enumerate(marks) if mark.startswith(f"{stage} started"))
                self.assertIn(f"removed the app from {clone}", marks[:started], out)
        self.assertEqual(status, 0, out)


# --- The app's Thread Sanitizer stage reads its counts from its result bundle ---
# xcodebuild: the build passes; under the real tsan_unit_tests.sh and gate_unit_tests.sh (-enableThreadSanitizer) it prints the
# log of 20 November 2026 and exits 65, and, when given -resultBundlePath, writes the bundle there with that night's results in it.
# xcresulttool answers from the bundle it is given and fails for one that is not there; the server's script and the simulators keep
# their stand-ins.
SANITIZER_XCODEBUILD = """#!/bin/sh
bundle=""; prev=""; sanitizer=""
for a; do [ "$prev" = -resultBundlePath ] && bundle=$a; [ "$a" = -enableThreadSanitizer ] && sanitizer=1; prev=$a; done
[ -n "$sanitizer" ] || { echo '** TEST BUILD SUCCEEDED **'; exit 0; }
[ -n "$bundle" ] && { mkdir -p "$bundle"; cp "$PL_BUNDLE_SUMMARY" "$bundle/summary.json"; }
cat "$PL_SANITIZER_LOG"
exit 65
"""
SANITIZER_XCRUN = """#!/bin/sh
if [ "$1" = xcresulttool ]; then
  p=""; prev=""
  for a; do [ "$prev" = --path ] && p=$a; prev=$a; done
  [ -e "$p/summary.json" ] || exit 1
  exec cat "$p/summary.json"
fi
exec "$(dirname "$0")/xcrun-devices" "$@"
"""


def read(path):
    with open(path) as f:
        return f.read()


class SanitizerStageReadsItsBundle(ScratchCheckouts):
    """A run of --only tsan through the real tsan_unit_tests.sh and gate_unit_tests.sh."""
    xcodebuild = SANITIZER_XCODEBUILD
    xcrun = SANITIZER_XCRUN
    app_files = {f"ios/Tools/{name}": read(os.path.join(TOOLS, name)) for name in ("tsan_unit_tests.sh", "gate_unit_tests.sh", "build_in_checkout.sh", "ios_project.sh")}

    def test_a_test_whose_process_a_race_report_ended_counts_as_failed(self):
        log, summary = os.path.join(self.tmp.name, "sanitizer.log"), os.path.join(self.tmp.name, "summary.json")
        write(log, CRASHED_NIGHT)
        write(summary, json.dumps(CRASHED_NIGHT_BUNDLE))
        _, out = self.finish(self.start(dict(self.env, PL_SANITIZER_LOG=log, PL_BUNDLE_SUMMARY=summary)))
        app = self.stages()[0]
        self.assertEqual(app[:5], ["App unit tests, Thread Sanitizer", "failed", "1103", "2", "1"], out)
        self.assertTrue(os.path.isdir(os.path.join(self.run_folder(), "tsan-app.xcresult")), "the bundle is not in the run's folder")
        with open(self.devices) as f:
            self.assertEqual(f.read(), DEVICE_BASE, "the gate script's simulator copy is still there")


def write(path, body):
    with open(path, "w") as f:
        f.write(body)
    os.chmod(path, 0o755)


if __name__ == "__main__":
    unittest.main()
