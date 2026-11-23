#!/usr/bin/env python3
"""Tests for the launchd job nightly_install.sh writes.

Intent (issue #596): the nightly run is not throttled when the Mac is busy. Without a ProcessType launchd starts the job in its
default class, which throttles its CPU and I/O: on a Mac at a load average of 650 to 960, a CPU benchmark started that way did on
average a third of the work it did started as Interactive, and the 19 November 2026 run ran out of time. So the job nightly_install.sh
loads is an Interactive one, the class launchd gives apps.

The test runs the real `install` with a scratch HOME and a stand-in launchctl on PATH, so nothing is scheduled on this Mac, and reads
the job's file as launchd would. Run with: python3 ios/Tools/test_nightly_install.py
"""

import os
import plistlib
import subprocess
import tempfile
import unittest

TOOLS = os.path.dirname(os.path.abspath(__file__))
LAUNCHCTL = '#!/bin/sh\necho "$*" >> "$HOME/launchctl.txt"\n'


class NightlyJob(unittest.TestCase):
    def test_the_job_is_loaded_as_an_interactive_one(self):
        with tempfile.TemporaryDirectory() as home:
            bins = os.path.join(home, "bin")
            os.mkdir(bins)
            with open(os.path.join(bins, "launchctl"), "w") as f:
                f.write(LAUNCHCTL)
            os.chmod(os.path.join(bins, "launchctl"), 0o755)
            env = dict(os.environ, HOME=home, PATH=bins + ":" + os.environ["PATH"])
            env.pop("PL_NIGHTLY_ISSUE", None)
            subprocess.run(["/bin/sh", os.path.join(TOOLS, "nightly_install.sh"), "install"], env=env, check=True,
                           capture_output=True, text=True)
            path = os.path.join(home, "Library", "LaunchAgents", "com.rojcarranza.praiselineup.nightly.plist")
            with open(path, "rb") as f:
                job = plistlib.load(f)
            with open(os.path.join(home, "launchctl.txt")) as f:
                loaded = f.read()
        self.assertEqual(job.get("ProcessType"), "Interactive")
        self.assertEqual(job.get("StartInterval"), 900, "the job must check every 15 minutes (PLS-675)")
        self.assertNotIn("StartCalendarInterval", job, "a fixed time of night would not start a run on a new commit")
        self.assertEqual(job["EnvironmentVariables"]["PL_NIGHTLY_ISSUE"], "690", "the job must comment each result on the results issue")
        self.assertIn(f"bootstrap gui/{os.getuid()} {path}", loaded, "install did not load the job it wrote")


if __name__ == "__main__":
    unittest.main()
