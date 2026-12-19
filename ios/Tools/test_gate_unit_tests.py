#!/usr/bin/env python3
"""Tests for gate_unit_tests.sh: the runs of one gate share a simulator copy and one build, a run by hand does not.

Why these tests exist: the test picker runs gate_unit_tests.sh once for each run it plans, up to one for each edited test file (164 for
one wide change), and each run copied a simulator, booted it and built the app: about 53 of each run's 75 seconds. The captain asked
that the script build once per gate and reuse one simulator copy (PLS-1165). The runs below are the real script with stand-in xcrun,
xcodebuild and caffeinate programs that log their arguments, and a stand-in `baseline` as the gate above the script.

Run with: python3 ios/Tools/test_gate_unit_tests.py
"""

import os
import shutil
import stat
import subprocess
import tempfile
import unittest

TOOLS = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.dirname(os.path.dirname(TOOLS))

XCRUN = """#!/bin/sh
# A device list in $FAKE/devices, one line per simulator: "<udid> <name>".
echo "xcrun $*" >> "$FAKE/log"
case "$1 $2" in
  "simctl list")
    echo "== Devices =="
    while read -r udid name; do echo "    $name ($udid) (Shutdown) "; done < "$FAKE/devices" ;;
  "simctl clone") udid=$(printf 'C%07d-0000-0000-0000-000000000000' "$(wc -l < "$FAKE/devices")"); echo "$udid $4" >> "$FAKE/devices"; echo "$udid" ;;
  "simctl erase") : ;;
  "simctl delete") grep -v "^$3 " "$FAKE/devices" > "$FAKE/devices.new"; mv "$FAKE/devices.new" "$FAKE/devices" ;;
esac
exit 0
"""
XCODEBUILD = '#!/bin/sh\necho "xcodebuild $*" >> "$FAKE/log"\nexit ${FAKE_XCODEBUILD_STATUS:-0}\n'
CAFFEINATE = "#!/bin/sh\nexit 0\n"
# Two runs one after the other, as the picker plans for a change that edits two test files.
BASELINE = '#!/bin/sh\nsh ios/Tools/gate_unit_tests.sh -only-testing:PraiseLineupTests/ASomeTests\nsh ios/Tools/gate_unit_tests.sh -only-testing:PraiseLineupTests/BSomeTests\n'


class GateUnitTests(unittest.TestCase):
    def setUp(self):
        self.scratch = os.path.realpath(tempfile.mkdtemp(prefix="gate-unit-"))
        self.addCleanup(shutil.rmtree, self.scratch, True)
        self.bin = os.path.join(self.scratch, "bin")
        os.makedirs(self.bin)
        for name, text in (("xcrun", XCRUN), ("xcodebuild", XCODEBUILD), ("caffeinate", CAFFEINATE)):
            self.program(name, text)
        self.fake = os.path.join(self.scratch, "fake")
        os.makedirs(self.fake)
        with open(os.path.join(self.fake, "devices"), "w") as f:
            f.write("00000000-0000-0000-0000-000000000001 PL-gate iPhone 18 Pro\n")
        # The script runs from its own repository's root, so a copy of the tools folder keeps the real project untouched.
        self.repo = os.path.join(self.scratch, "repo")
        os.makedirs(os.path.join(self.repo, "ios", "Tools"))
        for name in ("gate_unit_tests.sh", "make_gate_simulator.sh"):
            shutil.copy(os.path.join(TOOLS, name), os.path.join(self.repo, "ios", "Tools", name))
        self.tmp = os.path.join(self.scratch, "tmp")
        os.makedirs(self.tmp)

    def program(self, name, text, folder=None):
        path = os.path.join(folder or self.bin, name)
        with open(path, "w") as f:
            f.write(text)
        os.chmod(path, os.stat(path).st_mode | stat.S_IXUSR)
        return path

    def env(self, **extra):
        env = {k: v for k, v in os.environ.items() if k != "PL_GATE_OWNER"}
        env.update(PATH=self.bin + ":" + env["PATH"], FAKE=self.fake, TMPDIR=self.tmp, **extra)
        return env

    def run_script(self, command, **extra):
        return subprocess.run(command, cwd=self.repo, env=self.env(**extra), capture_output=True, text=True, timeout=60)  # baseline:allow-test-process: the script under test is a shell script

    def log(self):
        with open(os.path.join(self.fake, "log")) as f:
            return f.read().splitlines()

    def calls(self, word):
        return [line for line in self.log() if line.startswith("xcodebuild") and line.split()[-1] == word]

    def devices(self):
        with open(os.path.join(self.fake, "devices")) as f:
            return [line.split(" ", 1)[1].strip() for line in f]

    def under_baseline(self, word, folder_name=None, **extra):
        folder = os.path.join(self.scratch, folder_name or "gate-" + word)
        os.makedirs(folder)
        return self.run_script(["sh", self.program("baseline", BASELINE, folder), word], **extra)

    def test_runs_of_one_gate_build_once_and_share_a_copy(self):
        done = self.under_baseline("tests")
        self.assertEqual(done.returncode, 0, done.stderr)
        self.assertEqual(len(self.calls("build-for-testing")), 1)
        tests = self.calls("test-without-building")
        self.assertEqual(len(tests), 2)
        self.assertIn("-only-testing:PraiseLineupTests/ASomeTests", tests[0])
        self.assertIn("-only-testing:PraiseLineupTests/BSomeTests", tests[1])
        self.assertEqual(len([line for line in self.log() if line.startswith("xcrun simctl clone")]), 1)
        self.assertEqual(len(self.devices()), 2, "the copy stays for the gate's later runs")

    def test_a_gate_whose_program_path_has_a_space_is_still_found(self):
        """The real run found no gate when the program sat under a folder named Application Support."""
        done = self.under_baseline("tests", folder_name="Application Support")
        self.assertEqual(done.returncode, 0, done.stderr)
        self.assertEqual(len(self.calls("build-for-testing")), 1)

    def test_a_parent_that_only_names_baseline_and_tests_apart_is_no_gate(self):
        """An agent's command line lists skills such as baseline and gate-agent; only `baseline tests` together is a gate."""
        folder = os.path.join(self.scratch, "agent")
        os.makedirs(folder)
        agent = self.program("agent", BASELINE, folder)
        done = self.run_script(["sh", agent, "--skills", "personal:baseline,project:gate-agent", "tests"])
        self.assertEqual(done.returncode, 0, done.stderr)
        self.assertEqual(len(self.calls("build-for-testing")), 0)

    def test_a_shell_whose_command_text_names_baseline_tests_is_no_gate(self):
        """Claude Code runs a command as `zsh -c <text>`, and the text may be a commit message that says baseline tests."""
        text = 'echo "fix(gate): match only baseline tests" > /dev/null; sh ios/Tools/gate_unit_tests.sh; true'
        done = self.run_script(["sh", "-c", text])
        self.assertEqual(done.returncode, 0, done.stderr)
        self.assertEqual(len(self.calls("build-for-testing")), 0)
        self.assertEqual(self.devices(), ["PL-gate iPhone 18 Pro"])

    def test_each_shared_run_erases_the_copy_before_it_tests(self):
        """The alone runs prove a test leans on no other test's setup only if the app starts with fresh data."""
        self.assertEqual(self.under_baseline("tests").returncode, 0)
        steps = [("erase" if line.startswith("xcrun") else line.split()[-1]) for line in self.log() if line.startswith(("xcrun simctl erase", "xcodebuild"))]
        self.assertEqual(steps, ["erase", "build-for-testing", "test-without-building", "erase", "test-without-building"])

    def test_baseline_gate_is_not_a_gate_of_runs_but_its_picker_is(self):
        """baseline gate runs its own tests beside the picker's: a run started straight by it is a run by hand."""
        done = self.under_baseline("gate")
        self.assertEqual(done.returncode, 0, done.stderr)
        self.assertEqual(len(self.calls("build-for-testing")), 0)
        self.assertEqual(len(self.calls("test")), 2)
        self.assertEqual(self.devices(), ["PL-gate iPhone 18 Pro"])

    def test_a_run_by_hand_is_its_own_gate_and_deletes_its_copy(self):
        done = self.run_script(["sh", "ios/Tools/gate_unit_tests.sh"])
        self.assertEqual(done.returncode, 0, done.stderr)
        self.assertEqual(len(self.calls("build-for-testing")), 0)
        runs = [line for line in self.log() if line.startswith("xcodebuild") and line.endswith(" test")]
        self.assertEqual(len(runs), 1)
        self.assertIn("-only-testing:PraiseLineupTests", runs[0])
        self.assertEqual(self.devices(), ["PL-gate iPhone 18 Pro"])

    def test_the_next_run_deletes_the_copy_of_a_gate_that_has_gone(self):
        with open(os.path.join(self.fake, "devices"), "a") as f:
            f.write("0000000A-0000-0000-0000-000000000000 PL-gate run 999999 iPhone 18 Pro\n")
        os.makedirs(os.path.join(self.tmp, "PL-gate-build"))
        with open(os.path.join(self.tmp, "PL-gate-build", "999999"), "w"):
            pass
        done = self.run_script(["sh", "ios/Tools/gate_unit_tests.sh"])
        self.assertEqual(done.returncode, 0, done.stderr)
        self.assertEqual(self.devices(), ["PL-gate iPhone 18 Pro"])
        self.assertFalse(os.path.exists(os.path.join(self.tmp, "PL-gate-build", "999999")))

    def test_a_failed_build_leaves_no_built_marker(self):
        done = self.under_baseline("tests", FAKE_XCODEBUILD_STATUS="65")
        self.assertEqual(done.returncode, 1)
        self.assertEqual(os.listdir(os.path.join(self.tmp, "PL-gate-build")), [])
        self.assertEqual(len(self.calls("build-for-testing")), 2, "the next run builds again")


if __name__ == "__main__":
    unittest.main()
