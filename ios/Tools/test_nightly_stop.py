#!/usr/bin/env python3
"""Tests for how nightly_ui_tests.sh and nightly_summary.py report a run that was stopped (PLS-175).

Intent (PLS-175, the captain's words: "Find why the last nightly run stopped at its build"): a gate agent's
`timeout 3 nightly_ui_tests.sh --here --only tsan` stopped the build with a TERM, left stages.tsv empty, and the
run wrote "All stages passed." under "Nightly failed" into the real nightly folder and moved `latest`. So:
a run with no finished stage reads as failed, a stop records the stage it cut short and stops that build,
a trial never moves `latest`, and under the gate the script refuses to start without its own PE_NIGHTLY_HOME.

Everything runs in a scratch PE_NIGHTLY_HOME with stand-ins for xcodebuild, xcrun, osascript and caffeinate on
PATH; no simulator and no real nightly folder is touched. Run with: python3 ios/Tools/test_nightly_stop.py
"""

import os
import signal
import subprocess
import sys
import tempfile
import time
import unittest

TOOLS = os.path.dirname(os.path.abspath(__file__))
SCRIPT = os.path.join(TOOLS, "nightly_ui_tests.sh")
SUMMARY = os.path.join(TOOLS, "nightly_summary.py")

XCODEBUILD = """#!/bin/sh
# Prints what the real build printed before the stop, then works for a minute, noting the signal that stops it.
echo "started $$" >> "$PE_MARKS"
trap 'echo "got TERM" >> "$PE_MARKS"; exit 143' TERM
printf 'Resolve Package Graph\\nChecking out 5.0.1 of package ios-sdk\\n'
i=0; while [ $i -lt 60 ]; do sleep 1; i=$((i+1)); done
echo "** TEST BUILD SUCCEEDED **"
"""
XCRUN = """#!/bin/sh
case "$1 $2" in
  "simctl list") echo "    PE-gate iPhone 18 Pro (11111111-2222-3333-4444-555555555555) (Shutdown)" ;;
  "simctl clone") echo "AAAAAAAA-0000-0000-0000-000000000001" ;;
esac
exit 0
"""
OSASCRIPT = '#!/bin/sh\necho "notification: $*" >> "$PE_MARKS"\n'
CAFFEINATE = "#!/bin/sh\nexit 0\n"


def summary_cli(*args):
    return subprocess.run([sys.executable, "-I", SUMMARY, *args], capture_output=True, text=True, check=True).stdout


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
        self.env = dict(os.environ, PATH=bins + ":" + os.environ["PATH"], PE_NIGHTLY_HOME=self.home, PE_MARKS=self.marks)
        self.env.pop("NO_MISTAKES_GATE", None)

    def run_script(self, args, stop_after=None, env=None):
        """Runs the script in its own process group; after stop_after seconds sends the group a TERM, as timeout(1) does."""
        proc = subprocess.Popen(["/bin/sh", SCRIPT, *args], env=env or self.env, start_new_session=True,
                                stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
        if stop_after is not None:
            time.sleep(stop_after)
            os.killpg(proc.pid, signal.SIGTERM)
        try:
            out, _ = proc.communicate(timeout=30)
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
        status, _ = self.run_script(["--here", "--only", "tsan"], stop_after=3)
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
        self.run_script(["--here", "--only", "tsan"], stop_after=3)
        self.assertFalse(os.path.lexists(os.path.join(self.home, "latest")))

    def test_under_the_gate_the_script_needs_its_own_folder(self):
        env = dict(self.env, NO_MISTAKES_GATE="1")
        env.pop("PE_NIGHTLY_HOME")
        env["HOME"] = self.tmp.name
        status, out = self.run_script(["--here", "--only", "tsan"], env=env)
        self.assertEqual(status, 2)
        self.assertIn("PE_NIGHTLY_HOME", out)
        self.assertFalse(os.path.exists(os.path.join(self.tmp.name, "Library")), "it wrote into the nightly folder")


if __name__ == "__main__":
    unittest.main()
