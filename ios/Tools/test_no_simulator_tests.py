#!/usr/bin/env python3
"""Tests for no_simulator_tests.sh, which runs unit tests with no simulator, and for check_no_simulator.py, which checks its list.

Intent (the owner's approved plan "Run PraiseLineup's unit tests with no simulator"): simless is pinned to one release by commit and
built by one script, in the mode that uses no signing identity and no keychain; its caches stay under a set size and go when a task
closes; and a checked list names each test that still needs a simulator, with its reason.

Each launcher test runs a copy of the script in a scratch working copy with a scratch HOME. Git is real and fetches from a scratch
repository that stands where GitHub's is; swift and infinitary-stops-axi are stand-ins, so nothing is downloaded or compiled. The
stand-in swift "builds" a simless that notes how it was run. Run with: python3 ios/Tools/test_no_simulator_tests.py
"""

import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
import time
import unittest

import check_no_simulator

TOOLS = os.path.dirname(os.path.abspath(__file__))

SIMLESS = """#!/bin/sh
echo "simless $* in=$PWD mode=$SIMLESS_MODE ask=$SIMLESS_PERMISSIONS team=${SIMLESS_TEAM:-none} disk=$SIMLESS_DISK_LIMIT_GB cache=$SIMLESS_COMPILATION_CACHE" >> "$PL_MARKS"
case $1 in
  current) exit "${PL_STALE:-0}" ;;
  up) exit "${PL_BUILD_STATUS:-0}" ;;
esac
exit "${PL_SIMLESS_STATUS:-0}"
"""
SWIFT = """#!/bin/sh
echo "swift $1 $(cat "$5/release")" >> "$PL_MARKS"
[ -z "${PL_SWIFT_FAILS:-}" ] || exit 1
mkdir -p "$5/.build/release"
cp "$PL_SIMLESS" "$5/.build/release/simless"
"""
STOPS = """#!/bin/sh
if [ "${1:-}" = add ]; then echo "$3 | $4" >> "$HOME/stops"; echo "stop $4" >> "$PL_MARKS"; else cat "$HOME/stops" 2> /dev/null; fi
"""
SLOW = "print('')\n"


class LauncherTests(unittest.TestCase):
    def setUp(self):
        scratch = os.path.realpath(tempfile.mkdtemp())
        self.addCleanup(shutil.rmtree, scratch)
        # A space, as in the path of every task's working copy.
        self.copy = os.path.join(scratch, "a task", "praiselineup")
        tools = os.path.join(self.copy, "ios", "Tools")
        bin_folder = os.path.join(scratch, "bin")
        self.home = os.path.join(scratch, "home")
        self.upstream = os.path.join(scratch, "simless")
        for folder in (tools, bin_folder, self.home, self.upstream):
            os.makedirs(folder)
        self.write(os.path.join(bin_folder, "swift"), SWIFT)
        self.write(os.path.join(bin_folder, "infinitary-stops-axi"), STOPS)
        self.write(os.path.join(tools, "slow_tests.py"), SLOW)
        shutil.copy(os.path.join(TOOLS, "wake_test_apps.py"), tools)
        stand_in = os.path.join(scratch, "simless.sh")
        self.write(stand_in, SIMLESS)
        self.marks = os.path.join(scratch, "marks")
        self.env = {
            "PATH": bin_folder + ":" + os.environ["PATH"],
            "HOME": self.home,
            "PL_MARKS": self.marks,
            "PL_SIMLESS": stand_in,
            "GIT_CONFIG_COUNT": "2",
            "GIT_CONFIG_KEY_0": f"url.{self.upstream}.insteadOf",
            "GIT_CONFIG_VALUE_0": "https://github.com/abacusai/simless",
            "GIT_CONFIG_KEY_1": "uploadpack.allowAnySHA1InWant",
            "GIT_CONFIG_VALUE_1": "true",
        }
        pinned = self.release("pinned")
        self.release("newer")
        with open(os.path.join(TOOLS, "no_simulator_tests.sh")) as script:
            text, changed = re.subn(r"(?m)^commit=[0-9a-f]{40}\b", "commit=" + pinned, script.read())
        self.assertEqual(changed, 1, "the script pins one full commit")
        self.script = os.path.join(tools, "no_simulator_tests.sh")
        self.write(self.script, text)
        self.stop = f"sh '{self.script}' clean"

    def write(self, path, text):
        with open(path, "w") as file:
            file.write(text)
        os.chmod(path, 0o755)

    def release(self, name):
        """Commits a release to the scratch simless repository and returns its commit."""
        with open(os.path.join(self.upstream, "release"), "w") as file:
            file.write(name)
        git = ["git", "-C", self.upstream, "-c", "user.name=t", "-c", "user.email=t@example.com"]
        for words in (["init", "-q"], ["add", "release"], ["commit", "-q", "-m", name]):
            subprocess.run(git + words, check=True)
        return subprocess.run(git + ["rev-parse", "HEAD"], check=True, capture_output=True, text=True).stdout.strip()

    def run_script(self, *args, **env):
        """Runs the launcher; returns its exit status, what the stand-ins noted, and its error output."""
        if os.path.exists(self.marks):
            os.remove(self.marks)
        done = subprocess.run(["sh", self.script, *args], env={**self.env, **env}, capture_output=True, text=True)
        marks = []
        if os.path.exists(self.marks):
            with open(self.marks) as file:
                marks = file.read().splitlines()
        return done.returncode, marks, done.stderr

    def ran(self, words, disk="12"):
        return f"simless {words} in={self.copy} mode=native ask=deny team=none disk={disk} cache=worktree"

    def test_the_pinned_commit_is_built_once_though_a_newer_one_exists(self):
        status, marks, errors = self.run_script("test")
        self.assertEqual((status, marks[:2], marks[-1]), (0, ["swift build pinned", "stop " + self.stop], self.ran("test --no-build PraiseLineupTests")), errors)
        status, marks, errors = self.run_script("test", "PraiseLineupTests/ChartFitTests")
        self.assertEqual((status, marks), (0, [self.ran("current"), self.ran("test --no-build PraiseLineupTests/ChartFitTests")]), errors)

    def test_changed_code_is_built_first_and_a_failed_build_runs_no_test(self):
        status, marks, errors = self.run_script("test", PL_STALE="1")
        self.assertEqual((status, marks[-2:]), (0, [self.ran("up --no-tests"), self.ran("test --no-build PraiseLineupTests")]), errors)
        status, marks, errors = self.run_script("test", PL_STALE="1", PL_BUILD_STATUS="1")
        self.assertEqual((status, marks[-1]), (1, self.ran("up --no-tests")), errors)

    def test_settings_from_outside_cannot_turn_signing_or_macos_questions_on(self):
        status, marks, errors = self.run_script("test", SIMLESS_MODE="dfi", SIMLESS_TEAM="ABCDE12345", SIMLESS_PERMISSIONS="ask")
        self.assertEqual((status, marks[-1]), (0, self.ran("test --no-build PraiseLineupTests")), errors)

    def test_a_setting_from_outside_cannot_bring_back_the_compile_cache_that_clean_leaves(self):
        status, marks, errors = self.run_script("test", PL_STALE="1", SIMLESS_COMPILATION_CACHE="shared")
        self.assertEqual((status, marks[-2]), (0, self.ran("up --no-tests")), errors)

    def test_a_failed_test_run_fails_the_script(self):
        status, _, errors = self.run_script("test", PL_SIMLESS_STATUS="1")
        self.assertEqual(status, 1, errors)

    def test_a_build_that_fails_leaves_nothing_to_run_later(self):
        status, marks, errors = self.run_script("test", PL_SWIFT_FAILS="1")
        self.assertEqual((status, marks), (1, ["swift build pinned"]), errors)
        self.assertEqual(os.listdir(os.path.join(self.home, "Library/Caches/praiselineup/simless")), [])

    def test_the_stop_a_task_registers_deletes_its_builds(self):
        self.run_script("test")
        status, marks, errors = self.run_script("clean")
        self.assertEqual((status, marks), (0, [self.ran("clean")]), errors)

    def test_clean_before_the_first_run_builds_nothing(self):
        self.assertEqual(self.run_script("clean")[:2], (0, []))


class WakeTests(unittest.TestCase):
    """The bug: the first full run ended in "timed out waiting for response", with its hidden apps held at background priority."""

    def test_a_hidden_app_in_the_background_band_leaves_it_and_another_working_copys_stays(self):
        home = os.path.realpath(tempfile.mkdtemp())
        self.addCleanup(shutil.rmtree, home)
        cache = os.path.join(home, "Library/Caches/simless")
        slots, apps = [], []
        for number, worktree in ((1, "/tasks/other"), (2, "/tasks/mine")):  # ps lists the other one first, so it is passed over first
            slots.append({"bundleBase": "com.example.app", "kind": "test", "n": number, "worktree": worktree})
            app = os.path.join(cache, "slots", f"com.example.app.simless{number}-test", "Native", "App")
            os.makedirs(os.path.dirname(app))
            os.symlink("/bin/sleep", app)  # macOS kills a copy of a system program
            apps.append(subprocess.Popen([app, "600"]))
            self.addCleanup(apps[-1].wait)
            self.addCleanup(apps[-1].kill)
            subprocess.run(["taskpolicy", "-b", "-p", str(apps[-1].pid)], check=True)
            self.wait_until(lambda: self.look(apps[-1]) == ("4", app))
        with open(os.path.join(cache, "state.json"), "w") as file:
            json.dump({"slots": slots}, file)
        waker = subprocess.Popen([sys.executable, os.path.join(TOOLS, "wake_test_apps.py"), "/tasks/mine"], env={**os.environ, "HOME": home})
        self.addCleanup(waker.wait)
        self.addCleanup(waker.kill)
        self.wait_until(lambda: self.look(apps[1])[0] != "4")
        self.assertEqual(self.look(apps[0])[0], "4")

    def look(self, process):
        listed = subprocess.run(["ps", "-wwo", "pri=,comm=", "-p", str(process.pid)], capture_output=True, text=True).stdout
        return tuple(listed.strip().split(None, 1))

    def wait_until(self, reached):
        limit = time.monotonic() + 60
        while not reached():
            self.assertLess(time.monotonic(), limit, "not reached in 60 s")
            time.sleep(0.1)


class ListTests(unittest.TestCase):
    TARGETS = {"PraiseLineupTests": check_no_simulator.suites({
        "PlusTests.swift": "@MainActor\nfinal class PlusTests: XCTestCase {\n    func testABuyerHasPlus() async throws {\n    }\n}\n",
        "KeyTests.swift": '@Suite("Keys") struct KeyTests {\n    @Test(arguments: Key.all) func `a key reads back`(key: Key) {\n    }\n}\n',
    })}

    def faults(self, rows, **settings):
        return check_no_simulator.findings({**settings, "tests": {"simulatorOnly": rows}}, self.TARGETS)

    def test_a_suite_or_a_test_that_exists_passes(self):
        self.assertEqual(self.faults({
            "PraiseLineupTests/PlusTests": "StoreKit has no products there",
            "PraiseLineupTests/PlusTests/testABuyerHasPlus": "StoreKit has no products there",
            "PraiseLineupTests/KeyTests/a key reads back(key:)": "text is wider there",
        }), [])

    def test_a_renamed_test_and_a_deleted_suite_and_a_missing_reason_fail(self):
        for name, reason in (("PraiseLineupTests/PlusTests/testRenamed", "a reason"), ("PraiseLineupTests/GoneTests", "a reason"),
                             ("PraiseLineupTests/PlusTests", " ")):
            self.assertEqual(len(self.faults({name: reason})), 1, name)

    def test_the_mode_that_signs_fails(self):
        self.assertEqual(len(self.faults({}, mode="dfi")), 1)
        self.assertEqual(len(self.faults({}, team="ABCDE12345")), 1)


if __name__ == "__main__":
    unittest.main()
