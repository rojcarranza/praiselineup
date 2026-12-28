#!/usr/bin/env python3
"""Test that a test of task_simulator.sh ends the commands it started, also when it is stopped (simulator_stand_ins.py, end_with_test).

Intent, from the owner's words: "make your tests end what they start, also when a test is stopped". A time limit had stopped 18 tests,
and the 36 runs they had left waiting in line went on for good. Run with: python3 ios/Tools/test_simulator_stand_ins.py
"""
import os
import signal
import subprocess
import sys
import time
import unittest

TOOLS = os.path.dirname(os.path.abspath(__file__))

# A test with two runs that wait in line, one on each side of a turn, and a command of its own group. It prints its folder, then hangs.
HANGS = """
import subprocess, time, unittest
from test_task_simulator import BUSY_UDID, LAST_ID, OPEN_UDID, TASK, LineOfRuns, booted

class Hangs(LineOfRuns):
    def test_hangs(self):
        self.reads(booted(OPEN_UDID, BUSY_UDID))
        for task in (TASK, LAST_ID):
            self.start("run", task, *self.PROGRAM).stderr.readline()
        subprocess.Popen(["sh", "-c", "while :; do sleep 0.1; done", self.script])
        print(self.tmp.name, flush=True)
        time.sleep(300)

unittest.main()
"""


def commands_of(folder):
    listed = subprocess.run(["/bin/ps", "-axww", "-o", "args="], capture_output=True, text=True, check=True).stdout
    return [line for line in listed.splitlines() if folder + "/" in line]


class StoppedTest(unittest.TestCase):
    def test_a_stopped_tests_commands_end_with_it(self):
        for sent in (signal.SIGTERM, signal.SIGKILL):
            with self.subTest(sent=sent.name):
                test = subprocess.Popen([sys.executable, "-c", HANGS], cwd=TOOLS, text=True, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL,
                                        start_new_session=True)
                self.addCleanup(test.communicate)
                self.addCleanup(test.kill)
                folder = test.stdout.readline().strip()
                self.assertTrue(folder)
                self.addCleanup(subprocess.run, ["rm", "-rf", folder])
                self.addCleanup(subprocess.run, ["/usr/bin/pkill", "-KILL", "-f", folder + "/"])
                self.assertGreaterEqual(len(commands_of(folder)), 3)
                os.killpg(test.pid, sent)
                limit = time.monotonic() + 30
                while commands_of(folder):
                    self.assertLess(time.monotonic(), limit, "its commands still run")
                    time.sleep(0.1)


if __name__ == "__main__":
    unittest.main()
