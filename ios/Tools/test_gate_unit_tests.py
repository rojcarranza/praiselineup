#!/usr/bin/env python3
"""Tests for gate_unit_tests.sh: each run tests on a fresh simulator copy and deletes it.

Why these tests exist: the unit tests run inside the app, so a fresh simulator copy for each run gives every run fresh app data, and a
run alone still proves a test leans on no other test's setup. The runs below are the real script with stand-in xcrun, xcodebuild and
caffeinate programs that log their arguments.

Issue #1262 ("Let logic tests run without the app on a simulator"): the local packages' tests run with `swift test` on the Mac. The
GatePackages tests run the script with a stand-in `swift` too: an -only-testing argument naming a package's test target goes to swift
test and copies no simulator, a full run tests every package and the app, and a package test that hangs is stopped at the 60 seconds the
script allows a test, as xcodebuild stops an app test. package_tests.py --changed runs the package of every changed file whole. The
stand-in prints lines XCTest and Swift Testing printed in a real `swift test` run of the Domain package. Its test program has a process
group of its own, as the real one has (xctest and swiftpm-testing-helper, seen with Xcode 27.3), and no stop of a run may leave it running.

Run with: python3 ios/Tools/test_gate_unit_tests.py
"""

import itertools
import os
import shutil
import signal
import stat
import subprocess
import tempfile
import time
import unittest

from test_nightly_uncounted_crash import RUNNER_CRASH_PASSED, UNIT_CRASH_PASSED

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
XCODEBUILD = ('#!/bin/sh\necho "xcodebuild $*" >> "$FAKE/log"\necho "${TEST_RUNNER_PL_SLOW_TESTS-unset}" >> "$FAKE/slow"\n'
              'if [ -f "$FAKE/xcodebuild-output" ]; then cat "$FAKE/xcodebuild-output"; fi\n'
              'exit ${FAKE_XCODEBUILD_STATUS:-0}\n')
CAFFEINATE = "#!/bin/sh\nexit 0\n"
# A stand-in afplay: the silent clip audio_output_probe.py plays ends at once, or fails with $FAKE_AFPLAY_STATUS.
AFPLAY = '#!/bin/sh\nexit ${FAKE_AFPLAY_STATUS:-0}\n'
# A stand-in swift that logs its arguments and prints $FAKE/swift-output, where a line "SLEEP <seconds>" waits instead and a line "PROGRAM"
# starts a test program in a process group of its own and writes both process ids to $FAKE/processes. As the real
# `swift test` does when it writes to a pipe, it holds every line until it ends unless NSUnbufferedIO is YES. It saves settings as well,
# where a program that does not reach macOS's settings agent writes them.
SWIFT = """#!/bin/bash
echo "swift $*" >> "$FAKE/log"
echo "${PL_MAC_OUTPUT_STALLED:-unset}" >> "$FAKE/stalled"
{ echo settings > "$FAKE/Library/Preferences/suite.plist"; } 2> /dev/null
say() {
  while IFS= read -r line; do
    case $line in
      "SLEEP "*) sleep "${line#SLEEP }" ;;
      PROGRAM)
        set -m; sleep 60 & set +m  # job control gives the background job its own group
        echo "$$ $!" > "$FAKE/processes" ;;
      *) printf '%s\\n' "$line" ;;
    esac
  done < "$FAKE/swift-output"
}
if [ -f "$FAKE/swift-output" ]; then
  if [ "$NSUnbufferedIO" = YES ]; then say; else held=$(say); printf '%s\\n' "$held"; fi
fi
exit ${FAKE_SWIFT_STATUS:-0}
"""
class GateFixture(unittest.TestCase):
    def setUp(self):
        self.scratch = os.path.realpath(tempfile.mkdtemp(prefix="gate-unit-"))
        self.addCleanup(shutil.rmtree, self.scratch, True)
        self.bin = os.path.join(self.scratch, "bin")
        os.makedirs(self.bin)
        for name, text in (("xcrun", XCRUN), ("xcodebuild", XCODEBUILD), ("caffeinate", CAFFEINATE), ("afplay", AFPLAY), ("swift", SWIFT)):
            self.program(name, text)
        self.fake = os.path.join(self.scratch, "fake")
        os.makedirs(os.path.join(self.fake, "Library", "Preferences"))
        with open(os.path.join(self.fake, "devices"), "w") as f:
            f.write("00000000-0000-0000-0000-000000000001 PL-gate iPhone 18 Pro\n")
        # The script runs from its own repository's root, so a copy of the tools folder keeps the real project untouched.
        self.repo = os.path.join(self.scratch, "repo")
        os.makedirs(os.path.join(self.repo, "ios", "Tools"))
        for name in ("gate_unit_tests.sh", "make_gate_simulator.sh", "build_in_checkout.sh", "ios_project.sh", "package_tests.py", "audio_output_probe.py",
                     "end_session.py", "tsan_unit_tests.sh", "slow_tests.py"):
            shutil.copy(os.path.join(TOOLS, name), os.path.join(self.repo, "ios", "Tools", name))
        in_memory = os.path.join("proofs", "cases", "app", "settings-in-memory.sh")
        os.makedirs(os.path.dirname(os.path.join(self.repo, in_memory)))
        shutil.copy(os.path.join(TOOLS, "..", "..", in_memory), os.path.join(self.repo, in_memory))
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
        env = {k: v for k, v in os.environ.items() if k not in ("PL_GATE_OWNER", "TEST_RUNNER_PL_SLOW_TESTS")}
        env.update(PATH=self.bin + ":" + env["PATH"], FAKE=self.fake, TMPDIR=self.tmp, **extra)
        return env

    def run_script(self, command, **extra):
        return subprocess.run(command, cwd=self.repo, env=self.env(**extra), capture_output=True, text=True, timeout=120)

    def log(self):
        with open(os.path.join(self.fake, "log")) as f:
            return f.read().splitlines()

    def calls(self, word):
        return [line for line in self.log() if line.startswith("xcodebuild") and line.split()[-1] == word]

    def devices(self):
        with open(os.path.join(self.fake, "devices")) as f:
            return [line.split(" ", 1)[1].strip() for line in f]


class GateUnitTests(GateFixture):
    def test_each_run_tests_on_a_fresh_copy(self):
        """A fresh copy gives every run fresh app data, so a run alone still proves a test leans on no other test's setup."""
        for suite in ("ASomeTests", "BSomeTests"):
            done = self.run_script(["sh", "ios/Tools/gate_unit_tests.sh", "-only-testing:PraiseLineupTests/" + suite])
            self.assertEqual(done.returncode, 0, done.stderr)
        self.assertEqual(len([line for line in self.log() if line.startswith("xcrun simctl clone")]), 2)
        ids = [line.split("id=")[1].split()[0] for line in self.calls("test")]
        self.assertEqual(len(set(ids)), 2)
        self.assertFalse([line for line in self.log() if line.startswith("xcrun simctl erase")])

    def test_a_run_builds_as_it_tests_and_deletes_its_copy(self):
        done = self.run_script(["sh", "ios/Tools/gate_unit_tests.sh"])
        self.assertEqual(done.returncode, 0, done.stderr)
        self.assertEqual(len(self.calls("build-for-testing")), 0)
        runs = self.calls("test")
        self.assertEqual(len(runs), 1)
        self.assertIn("-only-testing:PraiseLineupTests", runs[0])
        self.assertEqual(self.devices(), ["PL-gate iPhone 18 Pro"])

    def test_the_next_run_deletes_the_copy_of_a_run_that_has_gone(self):
        with open(os.path.join(self.fake, "devices"), "a") as f:
            f.write("0000000A-0000-0000-0000-000000000000 PL-gate run 999999 iPhone 18 Pro\n")
        done = self.run_script(["sh", "ios/Tools/gate_unit_tests.sh"])
        self.assertEqual(done.returncode, 0, done.stderr)
        self.assertEqual(self.devices(), ["PL-gate iPhone 18 Pro"])

    def slow_asked(self, script):
        """What the script's xcodebuild was told to take, in a repository whose branch has changed nothing since origin/main."""
        env = {k: v for k, v in os.environ.items() if not k.startswith("GIT_")}
        who = ["-c", "user.name=Test", "-c", "user.email=test@example.invalid", "-c", "commit.gpgsign=false", "-c", "core.hooksPath=/dev/null"]
        for args in (["init", "-q"], ["add", "-A"], ["commit", "-q", "-m", "as on main"], ["update-ref", "refs/remotes/origin/main", "HEAD"]):
            subprocess.run(["git", "-C", self.repo, *who, *args], check=True, capture_output=True, env=env)
        done = self.run_script(["sh", "ios/Tools/" + script])
        self.assertEqual(done.returncode, 0, done.stdout + done.stderr)
        with open(os.path.join(self.fake, "slow")) as f:
            return f.read().splitlines()

    def test_the_full_runs_unit_run_takes_every_slow_test(self):
        """Intent (the owner's choice for the slowest unit tests): they run "when their code changes, plus any full run that remains". The
        full run's unit run is tsan_unit_tests.sh, on a main that has no change of its own to bring a group back."""
        self.assertEqual(self.slow_asked("tsan_unit_tests.sh"), ["all"])

    def test_a_run_by_hand_on_an_unchanged_branch_takes_no_slow_test(self):
        """Intent (the same choice): a run that no change and no full run asks for leaves the slow tests out."""
        self.assertEqual(self.slow_asked("gate_unit_tests.sh"), [""])

    def test_a_failed_app_run_fails_the_script_with_xcodebuilds_status(self):
        """tsan_unit_tests.sh runs again only a run where nothing but the app's tests failed, which this status tells it (issue #1318)."""
        done = self.run_script(["sh", "ios/Tools/gate_unit_tests.sh"], FAKE_XCODEBUILD_STATUS="65")
        self.assertEqual(done.returncode, 65)
        self.assertEqual(self.devices(), ["PL-gate iPhone 18 Pro"])


    def test_every_exit_status(self):
        """Intent (issue #1334): a run by hand fails when a test process died and xcodebuild recorded no failed test. The rule: the script
        passes only when the packages' tests and xcodebuild passed and xcodebuild started no test process again, and such a restart
        changes no other exit status. 65 is what tsan_unit_tests.sh reads as a failure of the app's tests (issue #1318). Every
        combination below runs the real script; the crash logs are test_nightly_uncounted_crash.py's."""
        output = os.path.join(self.fake, "xcodebuild-output")
        clean = "** TEST EXECUTE SUCCEEDED **\n"
        selections = {"everything": [], "the app": ["-only-testing:PraiseLineupTests/SyncTests"],
                      "a package": ["-only-testing:DomainTests/PadTests"]}
        for selected, swift, xcodebuild, log in itertools.product(
                selections, (0, 1), (0, 65, 70), (clean, UNIT_CRASH_PASSED, RUNNER_CRASH_PASSED)):
            with self.subTest(selected, swift=swift, xcodebuild=xcodebuild, log=log[:40]):
                with open(output, "w") as f:
                    f.write(log)
                done = self.run_script(["sh", "ios/Tools/gate_unit_tests.sh", *selections[selected]],
                                       FAKE_SWIFT_STATUS=str(swift), FAKE_XCODEBUILD_STATUS=str(xcodebuild))
                app_ran = selected != "a package"
                uncounted = app_ran and xcodebuild == 0 and log != clean
                if selected != "the app" and swift:
                    expected = 1
                elif not app_ran:
                    expected = 0
                else:
                    expected = 65 if uncounted else xcodebuild
                self.assertEqual(done.returncode, expected, done.stdout + done.stderr)
                self.assertEqual("error: a test process died" in done.stdout, uncounted, done.stdout)
                if app_ran:
                    self.assertIn(log, done.stdout)
                self.assertEqual(self.devices(), ["PL-gate iPhone 18 Pro"])


class GatePackages(GateFixture):
    """The local packages' tests run with `swift test`, never on a simulator (issue #1262)."""

    def swift_calls(self):
        return [line for line in self.log() if line.startswith("swift ")]

    def swift_test(self, package, options=""):
        """The call that tests a package. Swift reads Package.swift without its own sandbox there, which macOS starts none of inside another."""
        return f"swift test --package-path {os.path.join(self.repo, 'ios', 'Packages', package)}{options} --disable-sandbox"

    def test_a_run_naming_only_package_tests_copies_no_simulator_and_builds_no_app(self):
        done = self.run_script(["sh", "ios/Tools/gate_unit_tests.sh", "-only-testing:DomainTests/PadTests"])
        self.assertEqual(done.returncode, 0, done.stdout + done.stderr)
        self.assertEqual(self.swift_calls(), [self.swift_test("Domain", " --filter ^DomainTests\\.PadTests(/|$)")])
        self.assertFalse([line for line in self.log() if line.startswith(("xcodebuild", "xcrun simctl clone"))])

    def test_a_full_run_tests_every_package_whole_and_the_app_target(self):
        done = self.run_script(["sh", "ios/Tools/gate_unit_tests.sh"])
        self.assertEqual(done.returncode, 0, done.stdout + done.stderr)
        self.assertEqual(self.swift_calls(), [self.swift_test("ChordKit"), self.swift_test("Domain")])
        runs = [line for line in self.log() if line.startswith("xcodebuild") and line.endswith(" test")]
        self.assertEqual(len(runs), 1)
        self.assertIn("-only-testing:PraiseLineupTests ", runs[0])

    def test_package_and_app_arguments_each_reach_only_their_own_runner(self):
        done = self.run_script(["sh", "ios/Tools/gate_unit_tests.sh", "-only-testing:ChordKitTests",
                                "-only-testing:PraiseLineupTests/SyncTests", "-only-testing:DomainTests/PadTests/testPadHoldsTheKey"])
        self.assertEqual(done.returncode, 0, done.stdout + done.stderr)
        self.assertEqual(self.swift_calls(), [self.swift_test("ChordKit", " --filter ^ChordKitTests\\."),
                                              self.swift_test("Domain", " --filter ^DomainTests\\.PadTests/testPadHoldsTheKey(\\(\\))?$")])
        runs = [line for line in self.log() if line.startswith("xcodebuild") and line.endswith(" test")]
        self.assertEqual(len(runs), 1)
        self.assertIn("-only-testing:PraiseLineupTests/SyncTests", runs[0])
        self.assertNotIn("DomainTests", runs[0])
        self.assertNotIn("-only-testing:PraiseLineupTests ", runs[0])

    def test_the_settings_a_package_test_saves_stay_out_of_the_persons_own(self):
        """Issue #1686: each run left a file of every suite its tests made in the person's ~/Library/Preferences. What the script that starts
        Swift keeps in memory is test_proof_cases_sandbox.py's."""
        # It names a file of its own, since macOS does start a sandbox inside another that is the same.
        trial = '(version 1)(allow default)(deny file-read* (literal "/a-trial-of-this-test"))'
        if subprocess.run(["sandbox-exec", "-p", trial, "/usr/bin/true"], capture_output=True).returncode:
            self.skipTest("this session is in a sandbox itself, and macOS starts none inside another")
        done = self.run_script(["python3", "ios/Tools/package_tests.py", "-only-testing:DomainTests"])
        self.assertEqual(done.returncode, 0, done.stdout + done.stderr)
        self.assertEqual(self.swift_calls(), [self.swift_test("Domain", " --filter ^DomainTests\\.")])
        self.assertEqual(os.listdir(os.path.join(self.fake, "Library", "Preferences")), [])

    def test_a_failed_package_run_fails_the_run_though_the_app_passed(self):
        done = self.run_script(["sh", "ios/Tools/gate_unit_tests.sh"], FAKE_SWIFT_STATUS="1")
        self.assertEqual(done.returncode, 1)
        self.assertEqual(len([line for line in self.log() if line.startswith("xcodebuild") and line.endswith(" test")]), 1)

    def test_the_thread_sanitizer_run_builds_the_packages_with_it_and_sets_no_limit(self):
        done = self.run_script(["sh", "ios/Tools/tsan_unit_tests.sh"])
        self.assertEqual(done.returncode, 0, done.stdout + done.stderr)
        self.assertEqual(self.swift_calls()[0], self.swift_test("ChordKit", " --sanitize thread"))
        self.assertIn("-enableThreadSanitizer YES", [line for line in self.log() if line.startswith("xcodebuild")][0])

    def change(self, *paths):
        """A branch off main that changes these files."""
        def git(*args):
            subprocess.run(["git", "-c", "user.name=t", "-c", "user.email=t@example.invalid", *args], cwd=self.repo, env=self.env(),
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
        self.assertEqual(self.swift_calls(), [self.swift_test("Domain")])

    def test_a_change_outside_the_packages_runs_none_of_them(self):
        self.change("ios/PraiseLineup/Store/Store.swift")
        done = self.run_script(["python3", "ios/Tools/package_tests.py", "--changed"])
        self.assertEqual(done.returncode, 0, done.stdout + done.stderr)
        self.assertIn("changed packages: none", done.stdout)
        self.assertFalse(os.path.exists(os.path.join(self.fake, "log")))

    def test_a_change_that_cannot_be_read_runs_every_package(self):
        done = self.run_script(["python3", "ios/Tools/package_tests.py", "--changed"])
        self.assertEqual(done.returncode, 0, done.stdout + done.stderr)
        self.assertEqual(self.swift_calls(), [self.swift_test("ChordKit"), self.swift_test("Domain")])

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

    HANGS = ("PROGRAM", "Test Case '-[DomainTests.PadTests testPadHoldsTheKey]' started.", "SLEEP 30")

    def still_running(self):
        """Which of swift and its test program still run; each is stopped, so that a failing test leaves none."""
        with open(os.path.join(self.fake, "processes")) as f:
            processes = dict(zip(("swift", "the test program"), map(int, f.read().split())))
        os.remove(os.path.join(self.fake, "processes"))
        running = []
        for name, pid in processes.items():
            try:
                os.getsid(pid)  # refused for a process that has ended, also before its parent collects it
                os.kill(pid, signal.SIGKILL)
                running.append(name)
            except ProcessLookupError:
                pass
        return running

    def test_no_process_of_a_run_stopped_at_the_limit_is_left(self):
        """A test program that outlived its stopped run kept a processor busy until someone noticed it."""
        self.output(*self.HANGS)
        done = self.run_script(["python3", "ios/Tools/package_tests.py", "--limit", "1", "-only-testing:DomainTests"])
        self.assertIn("so the Domain run was stopped", done.stdout, done.stderr)
        self.assertEqual(done.returncode, 1)
        self.assertEqual(self.still_running(), [])

    def test_no_process_of_an_interrupted_run_is_left(self):
        self.output(*self.HANGS)
        interrupts = (signal.SIGINT, signal.SIGTERM, signal.SIGHUP)
        for sent in interrupts:
            with self.subTest(sent.name), subprocess.Popen(
                    ["python3", "ios/Tools/package_tests.py", "-only-testing:DomainTests"], cwd=self.repo, env=self.env(), text=True,
                    stdout=subprocess.PIPE, stderr=subprocess.DEVNULL,
                    preexec_fn=lambda: [signal.signal(each, signal.SIG_DFL) for each in interrupts]) as run:
                self.assertTrue(any(line.endswith("started.\n") for line in run.stdout), "the test never started")
                run.send_signal(sent)
                self.assertNotEqual(run.wait(timeout=60), 0)
                self.assertEqual(self.still_running(), [])


class GateSimulatorRuntime(unittest.TestCase):
    """Intent (PLS-1233, the captain's choice): the full run's stages run on iOS 27.0 like a task's checks, so the gate's base simulator
    they clone is on the lowest runtime at or above the app's 27.0, not simctl's newest; a base on another runtime is replaced.
    The iPhone UI stage has a base of its own (test_nightly_pictures_ios.py)."""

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
        return subprocess.run(["sh", os.path.join(TOOLS, "make_gate_simulator.sh")], env=env, capture_output=True, text=True, timeout=60)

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
