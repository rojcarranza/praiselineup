#!/usr/bin/env python3
"""Tests for hot_reload.sh, the launcher of the stoke release PraiseLineup pins in .stoke.json.

Intent (stoke's product requirements, section 6.3, issue #1121): the hot reload script is a thin launcher that fetches the exact
release named in .stoke.json and refuses a binary whose checksum differs. It runs on the task's own simulator (AGENTS.md,
"Simulators per task"), unless the caller names one.

Each test runs a copy of the script in a scratch working copy with a scratch HOME, the repository's own .stoke.json, and stand-ins
for curl, task_simulator.sh and the release binary, so nothing is downloaded and no simulator is touched. The stand-in release
notes how it was run. Run with: python3 ios/Tools/test_hot_reload.py
"""

import hashlib
import json
import os
import shutil
import subprocess
import tempfile
import unittest

TOOLS = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(TOOLS))

UDID = "1DDCDB06-4F8F-4A78-B38D-E5629B177B7C"

RELEASE = """#!/bin/sh
echo "stoke $* device=${STOKE_DEVICE:-none} settings=$STOKE_SETTINGS" >> "$PL_MARKS"
exit "${PL_STOKE_STATUS:-0}"
"""
# Writes $PL_DOWNLOAD where -o says, as `curl -fsSL -o <file> <url>` does, or fails as curl does on a missing release.
CURL = """#!/bin/sh
echo "curl $4" >> "$PL_MARKS"
[ -f "$PL_DOWNLOAD" ] || exit 22
cp "$PL_DOWNLOAD" "$3"
"""
TASK_SIMULATOR = f"""#!/bin/sh
echo "simulator $1" >> "$PL_MARKS"
[ "$1" != up ] || echo {UDID}
"""


class HotReloadLauncherTests(unittest.TestCase):
    def setUp(self):
        scratch = os.path.realpath(tempfile.mkdtemp())
        self.addCleanup(shutil.rmtree, scratch)
        self.copy = os.path.join(scratch, "praiselineup")
        tools = os.path.join(self.copy, "ios", "Tools")
        bin_folder = os.path.join(scratch, "bin")
        self.home = os.path.join(scratch, "home")
        for folder in (tools, bin_folder, self.home):
            os.makedirs(folder)
        shutil.copy(os.path.join(TOOLS, "hot_reload.sh"), tools)
        self.write(os.path.join(tools, "task_simulator.sh"), TASK_SIMULATOR)
        self.write(os.path.join(bin_folder, "curl"), CURL)
        self.download = os.path.join(scratch, "release")
        self.write(self.download, RELEASE)
        self.marks = os.path.join(scratch, "marks")
        with open(os.path.join(ROOT, ".stoke.json")) as settings:
            self.settings = json.load(settings)
        self.settings["checksum"] = "sha256:" + hashlib.sha256(RELEASE.encode()).hexdigest()
        self.settings_path = os.path.join(self.copy, ".stoke.json")
        with open(self.settings_path, "w") as settings:
            json.dump(self.settings, settings, indent=2)
        self.cached = os.path.join(self.home, "Library/Caches/praiselineup/stoke", "stoke-" + self.settings["stoke"])
        self.env = {
            "PATH": bin_folder + ":" + os.environ["PATH"],
            "HOME": self.home,
            "PL_MARKS": self.marks,
            "PL_DOWNLOAD": self.download,
        }

    def write(self, path, text):
        with open(path, "w") as file:
            file.write(text)
        os.chmod(path, 0o755)

    def run_script(self, *args, **env):
        """Runs the launcher; returns its exit status, what the stand-ins noted, and its error output."""
        if os.path.exists(self.marks):
            os.remove(self.marks)
        script = os.path.join(self.copy, "ios", "Tools", "hot_reload.sh")
        done = subprocess.run(["sh", script, *args], env={**self.env, **env}, capture_output=True, text=True)  # baseline:allow-test-process: the launcher is a shell script
        marks = []
        if os.path.exists(self.marks):
            with open(self.marks) as file:
                marks = file.read().splitlines()
        return done.returncode, marks, done.stderr

    def stoke_line(self, words, device="none"):
        return f"stoke {words} device={device} settings={self.settings_path}"

    def test_it_fetches_the_pinned_release_once_and_passes_its_answer_on(self):
        version = self.settings["stoke"]
        url = f"https://github.com/rojcarranza/stoke/releases/download/v{version}/stoke-{version}-macos-arm64"
        status, marks, errors = self.run_script("wait", "Some.swift", PL_STOKE_STATUS="2")
        self.assertEqual((status, marks), (2, [f"curl {url}", self.stoke_line("wait Some.swift")]), errors)
        status, marks, errors = self.run_script("wait", "Some.swift")
        self.assertEqual((status, marks), (0, [self.stoke_line("wait Some.swift")]), errors)

    def test_a_download_with_another_checksum_is_refused_and_never_run(self):
        self.write(self.download, RELEASE + "# another build\n")
        for args, expected in ((("wait", "Some.swift"), 3), (("start",), 1)):
            status, marks, errors = self.run_script(*args)
            self.assertEqual(status, expected, errors)
            self.assertEqual([mark.split()[0] for mark in marks], ["curl"])
            self.assertIn("refusing stoke", errors)
            self.assertEqual(os.listdir(os.path.dirname(self.cached)), [])

    def test_a_cached_binary_that_changed_is_replaced_before_anything_runs(self):
        os.makedirs(os.path.dirname(self.cached))
        self.write(self.cached, '#!/bin/sh\necho "changed binary ran" >> "$PL_MARKS"\n')
        status, marks, errors = self.run_script("relaunch")
        self.assertEqual(status, 0, errors)
        self.assertEqual([mark.split()[0] for mark in marks], ["curl", "stoke"])

    def test_a_release_that_cannot_be_downloaded_gives_wait_no_answer(self):
        os.remove(self.download)
        status, marks, errors = self.run_script("wait", "Some.swift")
        self.assertEqual(status, 3, errors)
        self.assertIn("could not download", errors)

    def test_start_runs_on_the_tasks_simulator_unless_the_caller_names_one(self):
        self.run_script("relaunch")  # fills the cache
        status, marks, errors = self.run_script("start", "--", "-plRoute", "settings")
        self.assertEqual(marks, ["simulator up", self.stoke_line("start -- -plRoute settings", UDID)], errors)
        _, marks, errors = self.run_script("start", STOKE_DEVICE="IPAD-ID")
        self.assertEqual(marks, [self.stoke_line("start", "IPAD-ID")], errors)
        _, marks, errors = self.run_script("start", "--device", "IPAD-ID")
        self.assertEqual(marks, [self.stoke_line("start --device IPAD-ID")], errors)

    def test_stop_ends_the_session_and_shuts_the_simulator_down(self):
        self.run_script("relaunch")
        status, marks, errors = self.run_script("stop", PL_STOKE_STATUS="1")
        self.assertEqual((status, marks), (1, [self.stoke_line("stop"), "simulator down"]), errors)

    def test_totals_reads_the_session_history_without_touching_a_simulator(self):
        # Intent (plan for making screen tasks use stoke, item 1): each screen task's report line is filled from stoke's totals,
        # which a task runs after its session has stopped, so the launcher must pass it to the pinned release and leave the
        # simulator alone.
        self.run_script("relaunch")
        status, marks, errors = self.run_script("totals")
        self.assertEqual((status, marks), (0, [self.stoke_line("totals")]), errors)


if __name__ == "__main__":
    unittest.main()
