#!/usr/bin/env python3
"""Tests for gate_unit_tests.sh: the runs of one gate share one build and each tests on a fresh simulator copy, a run by hand builds as it tests.

Why these tests exist: the test picker runs gate_unit_tests.sh once for each run it plans, up to one for each edited test file (164 for
one wide change), and each run copied a simulator, booted it and built the app: about 53 of each run's 75 seconds. The captain asked
that the script build once per gate (PLS-1165). A fresh simulator copy for each run stays, because it gives every run fresh app data, so a
run alone still proves a test leans on no other test's setup. The runs below are the real script with stand-in xcrun, xcodebuild and
caffeinate programs that log their arguments, and a stand-in `baseline` as the gate above the script.

Issue #1262 ("Let logic tests run without the app on a simulator"): the local packages' tests run with `swift test` on the Mac. The
GatePackages tests run the script with a stand-in `swift` too: an -only-testing argument naming a package's test target goes to swift
test and copies no simulator, a full run tests every package and the app, and a package test that hangs is stopped at the allowance the
gate gives a test (60 seconds, profile.json's unit_time_limit), as xcodebuild stops an app test. The issue's step 4 ("maps a changed file
to its package's tests"): package_tests.py --changed, in the gate's extra_tests, runs the package of every changed file whole, unless the
same gate's picker already did: measured on ten changes, four ran Domain's two minutes of tests twice, and the issue asks for a faster
gate. The stand-in prints lines XCTest and Swift Testing printed in a real `swift test` run of the Domain package.

Run with: python3 ios/Tools/test_gate_unit_tests.py
"""

import os
import shutil
import stat
import subprocess
import tempfile
import time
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
  "simctl clone") n=$(( $(cat "$FAKE/clones" 2> /dev/null || echo 0) + 1 )); echo "$n" > "$FAKE/clones"; udid=$(printf 'C%07d-0000-0000-0000-000000000000' "$n"); echo "$udid $4" >> "$FAKE/devices"; echo "$udid" ;;
  "simctl delete") grep -v "^$3 " "$FAKE/devices" > "$FAKE/devices.new"; mv "$FAKE/devices.new" "$FAKE/devices" ;;
esac
exit 0
"""

# A stand-in xcrun that answers the JSON lists make_gate_simulator.sh reads: the runtimes in $FAKE/runtimes ("<version> <identifier>" lines),
# the simulators in $FAKE/placed ("<runtime> <udid> <name>" lines), and logs create, shutdown and delete.
XCRUN_RUNTIMES = """#!/bin/sh
echo "xcrun $*" >> "$FAKE/log"
case "$*" in
  "simctl list -j runtimes available")
    python3 -I -c '
import json
print(json.dumps({"runtimes": [{"version": v, "identifier": i, "supportedDeviceTypes": [{"name": "iPhone 18 Pro", "identifier": "com.apple.CoreSimulator.SimDeviceType.iPhone-18-Pro"}]}
                                for v, i in (l.split() for l in open("'"$FAKE"'/runtimes"))]}))' ;;
  "simctl list devicetypes") echo "== Device Types =="; echo "iPhone 18 Pro (com.apple.CoreSimulator.SimDeviceType.iPhone-18-Pro)" ;;
  "simctl list -j devices available")
    python3 -I -c '
import json
out = {}
for l in open("'"$FAKE"'/placed"):
    runtime, udid, name = l.rstrip("\\n").split(" ", 2)
    out.setdefault(runtime, []).append({"udid": udid, "name": name})
print(json.dumps({"devices": out}))' ;;
  "simctl list devices available")
    echo "== Devices =="
    while read -r runtime udid name; do echo "    $name ($udid) (Shutdown) "; done < "$FAKE/placed" ;;
  "simctl create"*) echo "$5 NEW0 $3" >> "$FAKE/placed"; echo NEW0 ;;
  "simctl delete"*) grep -v " $3 " "$FAKE/placed" > "$FAKE/placed.new"; mv "$FAKE/placed.new" "$FAKE/placed" ;;
  "simctl rename"*) while read -r runtime udid name; do [ "$udid" = "$3" ] && name=$4; echo "$runtime $udid $name"; done < "$FAKE/placed" > "$FAKE/placed.new"; mv "$FAKE/placed.new" "$FAKE/placed" ;;
esac
exit 0
"""
XCODEBUILD = '#!/bin/sh\necho "xcodebuild $*" >> "$FAKE/log"\nexit ${FAKE_XCODEBUILD_STATUS:-0}\n'
CAFFEINATE = "#!/bin/sh\nexit 0\n"
# A stand-in afplay: the silent clip audio_output_probe.py plays ends at once, or fails with $FAKE_AFPLAY_STATUS.
AFPLAY = '#!/bin/sh\nexit ${FAKE_AFPLAY_STATUS:-0}\n'
# A stand-in swift that logs its arguments and prints $FAKE/swift-output, where a line "SLEEP <seconds>" waits instead. As the real
# `swift test` does when it writes to a pipe, it holds every line until it ends unless NSUnbufferedIO is YES.
SWIFT = """#!/bin/sh
echo "swift $*" >> "$FAKE/log"
echo "${PL_MAC_OUTPUT_STALLED:-unset}" >> "$FAKE/stalled"
say() {
  while IFS= read -r line; do
    case $line in "SLEEP "*) sleep "${line#SLEEP }" ;; *) printf '%s\\n' "$line" ;; esac
  done < "$FAKE/swift-output"
}
if [ -f "$FAKE/swift-output" ]; then
  if [ "$NSUnbufferedIO" = YES ]; then say; else held=$(say); printf '%s\\n' "$held"; fi
fi
exit ${FAKE_SWIFT_STATUS:-0}
"""
# Two runs one after the other, as the picker plans for a change that edits two test files.
BASELINE = '#!/bin/sh\nsh ios/Tools/gate_unit_tests.sh -only-testing:PraiseLineupTests/ASomeTests\nsh ios/Tools/gate_unit_tests.sh -only-testing:PraiseLineupTests/BSomeTests\n'


class GateFixture(unittest.TestCase):
    def setUp(self):
        self.scratch = os.path.realpath(tempfile.mkdtemp(prefix="gate-unit-"))
        self.addCleanup(shutil.rmtree, self.scratch, True)
        self.bin = os.path.join(self.scratch, "bin")
        os.makedirs(self.bin)
        for name, text in (("xcrun", XCRUN), ("xcodebuild", XCODEBUILD), ("caffeinate", CAFFEINATE), ("afplay", AFPLAY), ("swift", SWIFT)):
            self.program(name, text)
        self.fake = os.path.join(self.scratch, "fake")
        os.makedirs(self.fake)
        with open(os.path.join(self.fake, "devices"), "w") as f:
            f.write("00000000-0000-0000-0000-000000000001 PL-gate iPhone 18 Pro\n")
        # The script runs from its own repository's root, so a copy of the tools folder keeps the real project untouched.
        self.repo = os.path.join(self.scratch, "repo")
        os.makedirs(os.path.join(self.repo, "ios", "Tools"))
        for name in ("gate_unit_tests.sh", "make_gate_simulator.sh", "build_in_checkout.sh", "package_tests.py", "audio_output_probe.py",
                     "tsan_unit_tests.sh"):
            shutil.copy(os.path.join(TOOLS, name), os.path.join(self.repo, "ios", "Tools", name))
        for package in ("ChordKit", "Domain"):
            os.makedirs(os.path.join(self.repo, "ios", "Packages", package, "Tests", package + "Tests"))
            with open(os.path.join(self.repo, "ios", "Packages", package, "Package.swift"), "w") as f:
                f.write("// swift-tools-version: 6.2\n")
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
        return subprocess.run(command, cwd=self.repo, env=self.env(**extra), capture_output=True, text=True, timeout=120)  # baseline:allow-test-process: the script under test is a shell script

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


class GateUnitTests(GateFixture):
    def test_runs_of_one_gate_build_once(self):
        done = self.under_baseline("tests")
        self.assertEqual(done.returncode, 0, done.stderr)
        self.assertEqual(len(self.calls("build-for-testing")), 1)
        tests = self.calls("test-without-building")
        self.assertEqual(len(tests), 2)
        self.assertIn("-only-testing:PraiseLineupTests/ASomeTests", tests[0])
        self.assertIn("-only-testing:PraiseLineupTests/BSomeTests", tests[1])
        self.assertEqual(self.devices(), ["PL-gate iPhone 18 Pro"], "each run deletes its copy")

    def test_a_gate_whose_program_path_has_a_space_is_still_found(self):
        """The real run found no gate when the program sat under a folder named Application Support."""
        done = self.under_baseline("tests", folder_name="Application Support")
        self.assertEqual(done.returncode, 0, done.stderr)
        self.assertEqual(len(self.calls("build-for-testing")), 1)

    def test_a_parent_that_only_names_baseline_and_tests_apart_is_no_gate(self):
        """An agent's command line lists skills such as baseline and ios-tests; only `baseline tests` together is a gate."""
        folder = os.path.join(self.scratch, "agent")
        os.makedirs(folder)
        agent = self.program("agent", BASELINE, folder)
        done = self.run_script(["sh", agent, "--skills", "personal:baseline,project:ios-tests", "tests"])
        self.assertEqual(done.returncode, 0, done.stderr)
        self.assertEqual(len(self.calls("build-for-testing")), 0)

    def test_a_shell_whose_command_text_names_baseline_tests_is_no_gate(self):
        """Claude Code runs a command as `zsh -c <text>`, and the text may be a commit message that says baseline tests."""
        text = 'echo "fix(gate): match only baseline tests" > /dev/null; sh ios/Tools/gate_unit_tests.sh; true'
        done = self.run_script(["sh", "-c", text])
        self.assertEqual(done.returncode, 0, done.stderr)
        self.assertEqual(len(self.calls("build-for-testing")), 0)
        self.assertEqual(self.devices(), ["PL-gate iPhone 18 Pro"])

    def test_each_run_of_a_gate_tests_on_a_fresh_copy(self):
        """A fresh copy gives every run fresh app data, so a run alone still proves a test leans on no other test's setup."""
        self.assertEqual(self.under_baseline("tests").returncode, 0)
        self.assertEqual(len([line for line in self.log() if line.startswith("xcrun simctl clone")]), 2)
        ids = [line.split("id=")[1].split()[0] for line in self.calls("test-without-building")]
        self.assertEqual(len(set(ids)), 2)
        self.assertFalse([line for line in self.log() if line.startswith("xcrun simctl erase")])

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


class GatePackages(GateFixture):
    """The local packages' tests run with `swift test`, never on a simulator (issue #1262)."""

    def swift_calls(self):
        return [line for line in self.log() if line.startswith("swift ")]

    def package(self, name):
        return os.path.join(self.repo, "ios", "Packages", name)

    def test_a_run_naming_only_package_tests_copies_no_simulator_and_builds_no_app(self):
        done = self.run_script(["sh", "ios/Tools/gate_unit_tests.sh", "-only-testing:DomainTests/PadTests"])
        self.assertEqual(done.returncode, 0, done.stdout + done.stderr)
        self.assertEqual(self.swift_calls(), [f"swift test --package-path {self.package('Domain')} --filter ^DomainTests\\.PadTests(/|$)"])
        self.assertFalse([line for line in self.log() if line.startswith(("xcodebuild", "xcrun simctl clone"))])

    def test_a_full_run_tests_every_package_whole_and_the_app_target(self):
        done = self.run_script(["sh", "ios/Tools/gate_unit_tests.sh"])
        self.assertEqual(done.returncode, 0, done.stdout + done.stderr)
        self.assertEqual(self.swift_calls(), [f"swift test --package-path {self.package('ChordKit')}",
                                              f"swift test --package-path {self.package('Domain')}"])
        runs = [line for line in self.log() if line.startswith("xcodebuild") and line.endswith(" test")]
        self.assertEqual(len(runs), 1)
        self.assertIn("-only-testing:PraiseLineupTests ", runs[0])

    def test_package_and_app_arguments_each_reach_only_their_own_runner(self):
        done = self.run_script(["sh", "ios/Tools/gate_unit_tests.sh", "-only-testing:ChordKitTests",
                                "-only-testing:PraiseLineupTests/SyncTests", "-only-testing:DomainTests/PadTests/testPadHoldsTheKey"])
        self.assertEqual(done.returncode, 0, done.stdout + done.stderr)
        self.assertEqual(self.swift_calls(), [f"swift test --package-path {self.package('ChordKit')} --filter ^ChordKitTests\\.",
                                              f"swift test --package-path {self.package('Domain')} --filter "
                                              "^DomainTests\\.PadTests/testPadHoldsTheKey(\\(\\))?$"])
        runs = [line for line in self.log() if line.startswith("xcodebuild") and line.endswith(" test")]
        self.assertEqual(len(runs), 1)
        self.assertIn("-only-testing:PraiseLineupTests/SyncTests", runs[0])
        self.assertNotIn("DomainTests", runs[0])
        self.assertNotIn("-only-testing:PraiseLineupTests ", runs[0])

    def test_a_failed_package_run_fails_the_run_though_the_app_passed(self):
        done = self.run_script(["sh", "ios/Tools/gate_unit_tests.sh"], FAKE_SWIFT_STATUS="1")
        self.assertEqual(done.returncode, 1)
        self.assertEqual(len([line for line in self.log() if line.startswith("xcodebuild") and line.endswith(" test")]), 1)

    def test_the_thread_sanitizer_run_builds_the_packages_with_it_and_sets_no_limit(self):
        done = self.run_script(["sh", "ios/Tools/tsan_unit_tests.sh"])
        self.assertEqual(done.returncode, 0, done.stdout + done.stderr)
        self.assertEqual(self.swift_calls()[0], f"swift test --package-path {self.package('ChordKit')} --sanitize thread")
        self.assertIn("-enableThreadSanitizer YES", [line for line in self.log() if line.startswith("xcodebuild")][0])

    def change(self, *paths):
        """A branch off main that changes these files."""
        def git(*args):
            subprocess.run(["git", "-c", "user.name=t", "-c", "user.email=t@example.invalid", *args], cwd=self.repo, env=self.env(),  # baseline:allow-test-process: the script under test reads a real repository
                           check=True, capture_output=True)
        git("init", "-q", "-b", "main")
        git("add", "-A")
        git("commit", "-q", "-m", "base")
        git("checkout", "-q", "-b", "work")
        for path in paths:
            os.makedirs(os.path.dirname(os.path.join(self.repo, path)), exist_ok=True)
            with open(os.path.join(self.repo, path), "w") as f:
                f.write("// changed\n")
            git("add", "-A")
            git("commit", "-q", "-m", path)

    def test_a_changed_package_file_that_no_test_names_runs_its_package_whole_and_no_other(self):
        self.change("ios/Packages/Domain/Sources/Domain/SavedField.swift", "ios/PraiseLineup/Store/Store.swift")
        done = self.run_script(["python3", "ios/Tools/package_tests.py", "--changed"])
        self.assertEqual(done.returncode, 0, done.stdout + done.stderr)
        self.assertEqual(self.swift_calls(), [f"swift test --package-path {self.package('Domain')}"])

    def test_a_change_outside_the_packages_runs_none_of_them(self):
        self.change("ios/PraiseLineup/Store/Store.swift")
        done = self.run_script(["python3", "ios/Tools/package_tests.py", "--changed"])
        self.assertEqual(done.returncode, 0, done.stdout + done.stderr)
        self.assertIn("changed packages: none", done.stdout)
        self.assertFalse(os.path.exists(os.path.join(self.fake, "log")))

    def test_a_change_that_cannot_be_read_runs_every_package(self):
        done = self.run_script(["python3", "ios/Tools/package_tests.py", "--changed"])
        self.assertEqual(done.returncode, 0, done.stdout + done.stderr)
        self.assertEqual(self.swift_calls(), [f"swift test --package-path {self.package('ChordKit')}",
                                              f"swift test --package-path {self.package('Domain')}"])

    def gate(self, *commands, **extra):
        """`baseline gate` running these commands in turn, as it runs the picker and then each of the extra_tests."""
        folder = os.path.join(self.scratch, "gate-" + str(len(os.listdir(self.scratch))), "Application Support")
        os.makedirs(folder)
        return self.run_script(["sh", self.program("baseline", "#!/bin/sh\n" + "\n".join(commands) + "\n", folder), "gate", "."], **extra)

    PICKER_RUNS_ALL = "sh ios/Tools/gate_unit_tests.sh"
    CHANGED = "python3 ios/Tools/package_tests.py --changed"

    def test_a_changed_package_the_same_gate_already_ran_whole_is_not_run_again(self):
        self.change("ios/Packages/Domain/Sources/Domain/SavedField.swift")
        done = self.gate(self.PICKER_RUNS_ALL, self.CHANGED)
        self.assertEqual(done.returncode, 0, done.stdout + done.stderr)
        self.assertEqual(self.swift_calls(), [f"swift test --package-path {self.package('ChordKit')}",
                                              f"swift test --package-path {self.package('Domain')}"])
        self.assertIn("already passed whole in this gate: Domain", done.stdout)

    def test_a_changed_package_runs_whole_when_its_gate_ran_only_some_of_its_tests_or_they_failed(self):
        self.change("ios/Packages/Domain/Sources/Domain/SavedField.swift")
        whole = f"swift test --package-path {self.package('Domain')}"
        self.gate(self.PICKER_RUNS_ALL + " -only-testing:DomainTests/PadTests", self.CHANGED)
        self.assertEqual(self.swift_calls(), [whole + " --filter ^DomainTests\\.PadTests(/|$)", whole])
        os.remove(os.path.join(self.fake, "log"))
        self.assertEqual(self.gate(self.PICKER_RUNS_ALL, self.CHANGED, FAKE_SWIFT_STATUS="1").returncode, 1)
        self.assertEqual(self.swift_calls().count(whole), 2)

    def test_a_package_that_passed_whole_outside_this_gate_is_run_again(self):
        self.change("ios/Packages/Domain/Sources/Domain/SavedField.swift")
        whole = f"swift test --package-path {self.package('Domain')}"
        self.gate(self.PICKER_RUNS_ALL)
        self.gate(self.CHANGED)
        self.assertEqual(self.swift_calls().count(whole), 2, "the second gate runs what the first gate ran")
        # By hand comes after the gates and only once: under a real gate, a run by hand in this test belongs to that gate.
        self.run_script(self.CHANGED.split())
        self.assertEqual(self.swift_calls().count(whole), 3, "a run by hand runs what a gate ran")

    def test_the_package_tests_are_told_when_the_macs_audio_output_takes_nothing(self):
        """The captain's choice on PLS-826: "the real-player check while the Mac's sound works". That check moved to the Domain package, where
        the scheme's pre-action that told it no longer runs, so in the night's runs it would open an output that takes nothing."""
        def told(**extra):
            done = self.run_script(["sh", "ios/Tools/gate_unit_tests.sh", "-only-testing:DomainTests/MetronomeSoundTests"], **extra)
            self.assertEqual(done.returncode, 0, done.stdout + done.stderr)
            with open(os.path.join(self.fake, "stalled")) as f:
                return f.read().split()[-1]
        self.assertEqual(told(), "unset")
        self.assertEqual(told(FAKE_AFPLAY_STATUS="1"), "1")

    def output(self, *lines):
        with open(os.path.join(self.fake, "swift-output"), "w") as f:
            f.write("".join(line + "\n" for line in lines))

    def test_a_package_test_that_runs_over_the_allowance_is_stopped_and_named(self):
        self.output("Test Case '-[DomainTests.PadTests testPadHoldsTheKey]' started.", "SLEEP 30")
        started = time.monotonic()
        done = self.run_script(["sh", "ios/Tools/gate_unit_tests.sh", "-only-testing:DomainTests/PadTests"], PL_TEST_TIME_ALLOWANCE="1")
        self.assertLess(time.monotonic() - started, 20)
        self.assertEqual(done.returncode, 1)
        self.assertIn("error: -[DomainTests.PadTests testPadHoldsTheKey] ran longer than 1 seconds, so the Domain run was stopped", done.stdout)

    def test_a_swift_testing_case_line_starts_no_clock_of_its_own(self):
        """A parameterized test's cases print a start but no end; their test's end stops the clock."""
        self.output("◇ Test aSongsKeyGivesASoftPadOnItsRootWithNoThird(key:) started.",
                    "◇ Test case passing 1 argument key → \"A\" to aSongsKeyGivesASoftPadOnItsRootWithNoThird(key:) started.",
                    "✔ Test aSongsKeyGivesASoftPadOnItsRootWithNoThird(key:) with 17 test cases passed after 2.670 seconds.",
                    "◇ Test theLoopPlaysOnWithoutAClick() started.", "✔ Test theLoopPlaysOnWithoutAClick() passed after 0.330 seconds.",
                    "SLEEP 3", "✔ Test run with 5 tests in 1 suite passed after 3.612 seconds.")
        done = self.run_script(["sh", "ios/Tools/gate_unit_tests.sh", "-only-testing:DomainTests/PadTests"], PL_TEST_TIME_ALLOWANCE="1")
        self.assertEqual(done.returncode, 0, done.stdout + done.stderr)

    def test_a_swift_testing_test_that_runs_over_the_allowance_is_stopped(self):
        self.output("◇ Test theLoopPlaysOnWithoutAClick() started.", "SLEEP 30")
        done = self.run_script(["sh", "ios/Tools/gate_unit_tests.sh", "-only-testing:DomainTests/PadTests"], PL_TEST_TIME_ALLOWANCE="1")
        self.assertEqual(done.returncode, 1)
        self.assertIn("error: theLoopPlaysOnWithoutAClick() ran longer than 1 seconds", done.stdout)


class GateSimulatorRuntime(unittest.TestCase):
    """Intent (PLS-1233, the captain's choice): the nightly's iPhone stage runs on iOS 27.0 like a task's checks, so the gate's base simulator
    it clones is on the lowest runtime at or above the app's 27.0, not simctl's newest; a base on another runtime is replaced."""

    RUNTIMES = "27.0 com.apple.CoreSimulator.SimRuntime.iOS-27-0\n27.2 com.apple.CoreSimulator.SimRuntime.iOS-27-2\n27.3 com.apple.CoreSimulator.SimRuntime.iOS-27-3\n"
    R270 = "com.apple.CoreSimulator.SimRuntime.iOS-27-0"
    R272 = "com.apple.CoreSimulator.SimRuntime.iOS-27-2"

    def start(self, placed):
        scratch = os.path.realpath(tempfile.mkdtemp(prefix="gate-runtime-"))
        self.addCleanup(shutil.rmtree, scratch, True)
        self.fake = os.path.join(scratch, "fake")
        bin_dir = os.path.join(scratch, "bin")
        os.makedirs(self.fake)
        os.makedirs(bin_dir)
        path = os.path.join(bin_dir, "xcrun")
        with open(path, "w") as f:
            f.write(XCRUN_RUNTIMES)
        os.chmod(path, os.stat(path).st_mode | stat.S_IXUSR)
        with open(os.path.join(self.fake, "runtimes"), "w") as f:
            f.write(self.RUNTIMES)
        with open(os.path.join(self.fake, "placed"), "w") as f:
            f.write(placed)
        env = dict(os.environ, PL_SIM_RUNTIME="", PATH=bin_dir + ":" + os.environ["PATH"], FAKE=self.fake)
        return subprocess.run(["sh", os.path.join(TOOLS, "make_gate_simulator.sh")], env=env, capture_output=True, text=True, timeout=60)  # baseline:allow-test-process: the script under test is a shell script

    def placed(self):
        with open(os.path.join(self.fake, "placed")) as f:
            return [line.split(" ", 2) for line in f.read().splitlines()]

    def log(self):
        with open(os.path.join(self.fake, "log")) as f:
            return f.read().splitlines()

    def test_a_new_base_is_made_on_the_lowest_runtime_not_the_newest(self):
        done = self.start("")
        self.assertEqual(done.returncode, 0, done.stderr)
        self.assertEqual(self.placed(), [[self.R270, "NEW0", "PL-gate iPhone 18 Pro"]])

    def test_a_base_on_a_newer_runtime_is_replaced_by_one_on_the_lowest(self):
        done = self.start(self.R272 + " OLD1 PL-gate iPhone 18 Pro\n")
        self.assertEqual(done.returncode, 0, done.stderr)
        self.assertEqual(self.placed(), [[self.R270, "NEW0", "PL-gate iPhone 18 Pro"]])

    def test_a_base_already_on_the_lowest_runtime_is_left_alone(self):
        done = self.start(self.R270 + " OLD1 PL-gate iPhone 18 Pro\n")
        self.assertEqual(done.returncode, 0, done.stderr)
        self.assertEqual(self.placed(), [[self.R270, "OLD1", "PL-gate iPhone 18 Pro"]])
        self.assertFalse([line for line in self.log() if line.startswith(("xcrun simctl create", "xcrun simctl delete"))])


if __name__ == "__main__":
    unittest.main()
