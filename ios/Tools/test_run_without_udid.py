#!/usr/bin/env python3
"""Tests for a task_simulator.sh run whose program holds no {udid}.

Intent (the issue's report): zsh takes an unquoted {udid} before a redirect as part of the redirect, so a run waited over three
hours for a simulator and its program then started without an id and failed at once. Such a run is refused before it waits for
anything, and one that needs no id is still possible.

They run the script as test_task_simulator.py does, with its stand-ins. Run with: python3 ios/Tools/test_run_without_udid.py
"""
import os
import subprocess
import unittest

from test_task_simulator import BUSY_UDID, OPEN_UDID, TASK, UDID, LineOfRuns, booted

SIZES = {"without sizes": "", "with sizes": "--processors 4 --memory-mib 4000 "}


class RunWithoutUdid(LineOfRuns):
    def setUp(self):
        super().setUp()
        # The steps of the run that failed, cut to the line that needed the id.
        self.steps = os.path.join(self.tmp.name, "steps.sh")
        with open(self.steps, "w") as f:
            f.write('set -eu\necho "testing on $1"\n')
        self.log = os.path.join(self.tmp.name, "steps.log")

    def in_zsh(self, words):
        """Types a run in zsh, the shell of the report, with its output sent to a file."""
        command = f'sh "$SCRIPT" run --task {TASK} {words} > "$LOG"'
        env = dict(self.env, SCRIPT=self.script, STEPS=self.steps, LOG=self.log)
        process = subprocess.Popen(["/bin/zsh", "-fc", command], env=env, text=True, stdin=subprocess.DEVNULL, stdout=subprocess.PIPE,
                                   stderr=subprocess.PIPE, start_new_session=True)
        self.addCleanup(process.communicate)
        self.addCleanup(self.stop, process)
        return process

    def assert_prints(self, words, text):
        self.reads(booted(UDID))
        process = self.in_zsh(words)
        errors = process.communicate(timeout=60)[1]
        self.assertEqual(process.returncode, 0, errors)
        with open(self.log) as f:
            self.assertEqual(f.read(), text)

    def test_a_run_whose_placeholder_zsh_dropped_is_refused_before_it_waits(self):
        # Both places are taken, so the first line of a run that is let through says it waits.
        self.reads(booted(OPEN_UDID, BUSY_UDID))
        for name, sizes in SIZES.items():
            with self.subTest(name):
                process = self.in_zsh(f'{sizes}-- sh "$STEPS" {{udid}}')
                try:
                    self.assertIn("refused: no argument of the program holds {udid}", process.stderr.readline())
                    advice = process.stderr.read()
                    self.assertEqual(process.wait(timeout=60), 2)
                finally:
                    # Here and not at the test's end, or the next run would stand in line behind this one.
                    self.stop(process)
                self.assertIn("'{udid}'", advice)
                self.assertIn("--no-udid", advice)
                self.assertEqual(self.changes(), "", "a refused run stood in the Mac's line or touched a simulator")

    def test_the_same_run_with_the_placeholder_in_quotes_gets_the_id(self):
        for name, sizes in SIZES.items():
            with self.subTest(name):
                self.assert_prints(f"{sizes}-- sh \"$STEPS\" '{{udid}}'", f"testing on {UDID}\n")

    def test_a_run_that_says_it_needs_no_id_runs_its_program(self):
        for name, sizes in SIZES.items():
            with self.subTest(name):
                self.assert_prints(f"{sizes}--no-udid -- echo no id", "no id\n")


if __name__ == "__main__":
    unittest.main()
