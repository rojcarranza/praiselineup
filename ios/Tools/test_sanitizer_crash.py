#!/usr/bin/env python3
"""Tests for the Thread Sanitizer stage when the sanitizer itself crashes: sanitizer_crash.py, the loop in tsan_unit_tests.sh and the
row nightly_summary.py makes of its log.

Intent (issue #1318): on 24 December 2026 the stage failed because Xcode's sanitizer crashed in its own MetaMap::AllocBlock, by a bug
llvm-project pull request 210716 fixes. Two rules, checked over every case below:

1. A run is run again only when everything that failed in it is a crash of the sanitizer in MetaMap::AllocBlock.
2. The stage passes only when its last run ended with no failed test, no crash and no race report, and each run before it was one rule 1
   runs again; it runs three times at most.

The scripts are the real ones. A stand-in xcodebuild writes what the real one left: the log lines, the result bundle's summary and the
crash report of each process that ended. The lines and the summary of the crash are those of 24 December 2026, the race report that of
20 November 2026 (test_nightly_summary.py), and the stacks are real: the sanitizer's crash of 24 December, and LLVM's bug at its other
place, MetaMap::ResetRange, from a C program run on an iPhone simulator, which stands for a crash of the sanitizer the rules do not name.
A stack is in the crash report, or in the log as the sanitizer wrote it for a C program when it did not crash again and the Mac saved none.
What xcodebuild leaves of a crash it failed no test for is from a test made to trap once as it started, on an iPhone simulator with Xcode 27.3.
Run with: python3 ios/Tools/test_sanitizer_crash.py
"""

import itertools
import json
import os
import shutil
import subprocess
import sys
import tempfile
import unittest
from concurrent.futures import ThreadPoolExecutor

TOOLS = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, TOOLS)
import sanitizer_crash  # noqa: E402
from test_gate_unit_tests import CAFFEINATE, XCRUN  # noqa: E402

SANITIZER = "libclang_rt.tsan_iossim_dynamic.dylib"
# The crashed thread's stack of 24 December 2026, innermost first, its middle left out: the sanitizer crashed again while it wrote its report.
ALLOC_BLOCK = [
    ("libsystem_kernel.dylib", "__pthread_kill"), ("libsystem_c.dylib", "abort"), (SANITIZER, "wrap_abort"),
    ("libsystem_malloc.dylib", "malloc_vreport"), ("libc++abi.dylib", "__cxa_demangle"),
    (SANITIZER, "__sanitizer::DemangleSwiftAndCXX(char const*)"), (SANITIZER, "__sanitizer::StackTrace::Print() const"),
    ("libsystem_platform.dylib", "_sigtramp"),
    (SANITIZER, "__tsan::MetaMap::AllocBlock(__tsan::ThreadState*, unsigned long, unsigned long, unsigned long)"),
    (SANITIZER, "__tsan::user_alloc_internal(__tsan::ThreadState*, unsigned long, unsigned long, unsigned long, bool)"),
    (SANITIZER, "wrap_posix_memalign"), ("Espresso", "Espresso::kern_alloc_uninitialized(unsigned long)"),
]
RESET_RANGE = [
    ("libsystem_platform.dylib", "_os_unfair_lock_recursive_abort"), (SANITIZER, "__sanitizer::StackTrace::Print() const"),
    ("libsystem_platform.dylib", "_sigtramp"),
    (SANITIZER, "__tsan::MetaMap::ResetRange(__tsan::Processor*, unsigned long, unsigned long, bool)"),
    (SANITIZER, "__tsan::UnmapShadow(__tsan::ThreadState*, unsigned long, unsigned long)"), (SANITIZER, "wrap_mach_vm_deallocate"),
]
# A bad address read by the app's own code, which the sanitizer's handler also catches, and one it reads while it allocates.
APP_SEGV = [
    ("libsystem_kernel.dylib", "__pthread_kill"), (SANITIZER, "__sanitizer::Abort()"), ("libsystem_platform.dylib", "_sigtramp"),
    ("PraiseLineup.debug.dylib", "static PictureSheet.readLines(_:firstLook:)"),
    (SANITIZER, "__tsan::MetaMap::AllocBlock(__tsan::ThreadState*, unsigned long, unsigned long, unsigned long)"),
]
# A Swift trap: the sanitizer writes nothing about it.
APP_TRAP = [("libswiftCore.dylib", "_assertionFailure(_:_:file:line:flags:)"), ("PraiseLineup.debug.dylib", "static SongImport.candidate(for:)")]

SEGV_LINES = """ThreadSanitizer:DEADLYSIGNAL
=={pid}==ERROR: ThreadSanitizer: SEGV on unknown address 0x303822970000 (pc 0x000101310a3c bp 0x007020f34440 sp 0x007020f34400 T43296236)
=={pid}==The signal is caused by a WRITE memory access.
"""
CRASHED_AGAIN = "PraiseLineup({pid},0x7020f37000) malloc: *** error for object 0x703a002400: pointer being freed was not allocated\n"
# How its report goes on when it does not crash again, from the C program's log.
REGISTERS = """
=={pid}==Register values:
 x[0] = 0x0000000000000015   x[1] = 0x0000000000000000   x[2] = 0x0000000000000003   x[3] = 0x0000000000000000
ThreadSanitizer can not provide additional info.
SUMMARY: ThreadSanitizer: SEGV v.c:9 in takes
=={pid}==ABORTING
"""
RESTART = "\nRestarting after unexpected exit, crash, or test timeout; summary will include totals from previous launches.\n\n"
RACE = """==================
WARNING: ThreadSanitizer: Swift access race (pid=45206)
  Read of size 8 at 0x000113804478 by thread T5:
SUMMARY: ThreadSanitizer: Swift access race (PraiseLineupTests:arm64+0x210b0) in static PraiseLineupTests.StubServer.waitUntilHeld
==================
"""
PASSED = "\t Executed 1040 tests, with 1 test skipped and 0 failures (0 unexpected) in 586.759 (587.431) seconds\n"

# What can happen in one run, each with the lines it writes, the failures xcodebuild lists for it and the stack of its crash report.
ALLOC, ALLOC_UNSAVED, ALLOC_LOGGED, ALLOC_UNHEARD, RESET, SEGV, SEGV_LOGGED, TRAP, TRAP_UNHEARD, REPORTED_RACE, ASSERTION, PACKAGE = EVENTS = (
    "the sanitizer crashes in AllocBlock", "it crashes there and nothing has the stack", "it crashes there and only the log has the stack",
    "it crashes there and no test is failed for it", "the sanitizer crashes in ResetRange", "the app reads a bad address",
    "the app reads one and only the log has the stack", "the app traps", "the app traps and no test is failed for it",
    "a race is reported and no test fails", "a test's expectation fails", "a package's test fails")
# A process that dies before xcodebuild heard which test had started: it runs that test again, fails none when that passes, and exits 0.
UNHEARD = {ALLOC_UNHEARD, TRAP_UNHEARD}
REPORTED = {ALLOC: ALLOC_BLOCK, ALLOC_UNHEARD: ALLOC_BLOCK, RESET: RESET_RANGE, SEGV: APP_SEGV, TRAP: APP_TRAP, TRAP_UNHEARD: APP_TRAP}
LOGGED = {ALLOC_LOGGED: ALLOC_BLOCK, SEGV_LOGGED: APP_SEGV}
CRASH_ONLY = {ALLOC, ALLOC_LOGGED, ALLOC_UNHEARD}


def logged_stack(stack):
    """The frames the sanitizer writes for a crash it caught: those under the signal handler's."""
    under = stack[[symbol for _, symbol in stack].index("_sigtramp") + 1:]
    return "".join(f"    #{number} {symbol} <null> ({library}:arm64+0x{0x84500 + number:x})\n" for number, (library, symbol) in enumerate(under))


def left_behind(events):
    """What a run in which these events happened leaves: its log, its bundle's summary and its crash reports by process."""
    log, failures, reports = "", [], {}
    for pid, event in enumerate(EVENTS, start=55427):
        if event not in events or event == PACKAGE:
            continue
        test = f"SongImportContentTests/theSameChordSheetReadsTheSameUnderAnyFileName{pid}(_:)"
        if event == REPORTED_RACE:
            log += RACE
        elif event == ASSERTION:
            failures.append({"testIdentifierString": test, "testName": test, "failureText": "Expectation failed: (read → 5) == 6"})
        else:
            if event in LOGGED:
                log += SEGV_LINES.format(pid=pid) + logged_stack(LOGGED[event]) + REGISTERS.format(pid=pid)
            elif event not in (TRAP, TRAP_UNHEARD):
                log += (SEGV_LINES + CRASHED_AGAIN).format(pid=pid)
            log += RESTART
            if event not in UNHEARD:
                failures.append({"testIdentifierString": test, "testName": test, "failureText": "Crash: PraiseLineup"})
            if event in REPORTED:
                reports[pid] = REPORTED[event]
    bundle = {"failedTests": len(failures), "passedTests": 1739, "skippedTests": 15, "testFailures": failures}
    return log + PASSED, bundle, reports


def saved_report(pid, stack):
    """A crash report as the Mac saves it: a line naming the app, then the report, its frames naming their library by number."""
    libraries = sorted({library for library, _ in stack})
    frames = [{"imageIndex": libraries.index(library), "imageOffset": 0, "symbol": symbol} for library, symbol in stack]
    return json.dumps({"app_name": "PraiseLineup"}) + "\n" + json.dumps({
        "pid": pid, "procName": "PraiseLineup", "faultingThread": 1, "usedImages": [{"name": name} for name in libraries],
        "threads": [{"frames": [{"imageIndex": 0, "imageOffset": 0, "symbol": "semaphore_wait_trap"}]}, {"triggered": True, "frames": frames}]})


# xcodebuild: plays the next run in $FAKE/runs, a folder for each: log, status, summary.json and the crash reports it saves.
XCODEBUILD = """#!/bin/sh
echo started >> "$FAKE/started"
run=$FAKE/runs/$(($(wc -l < "$FAKE/started")))
bundle=""; previous=""
for a; do [ "$previous" = -resultBundlePath ] && bundle=$a; previous=$a; done
if [ -n "$bundle" ]; then
  [ -e "$bundle" ] && { echo "error: Existing file at -resultBundlePath"; exit 64; }
  mkdir -p "$bundle"
  cp "$run/summary.json" "$bundle"
fi
cp "$run"/*.ips "$HOME/Library/Logs/DiagnosticReports" 2> /dev/null
cat "$run/log"
exit "$(cat "$run/status")"
"""
XCRUN_WITH_BUNDLES = """#!/bin/sh
[ "$1" = xcresulttool ] || exec "$(dirname "$0")/xcrun-devices" "$@"
while [ $# -gt 0 ]; do [ "$1" = --path ] && bundle=$2; shift; done
exec cat "$bundle/summary.json"
"""
# swift test: the packages' tests, which fail in a run whose folder holds package-fails.
SWIFT = """#!/bin/sh
run=$(($(wc -l < "$FAKE/started") + 1))
[ ! -e "$FAKE/runs/$run/package-fails" ]
"""


class Stage:
    """The app's Thread Sanitizer stage in a scratch checkout, as the full run starts it."""

    def __init__(self, runs):
        self.folder = os.path.realpath(tempfile.mkdtemp(prefix="sanitizer-crash-"))
        self.reports = os.path.join(self.folder, "home/Library/Logs/DiagnosticReports")
        fake, tools = os.path.join(self.folder, "fake"), os.path.join(self.folder, "repo/ios/Tools")
        for path in (self.reports, fake, tools, os.path.join(self.folder, "bin"), os.path.join(self.folder, "tmp"),
                     os.path.join(self.folder, "repo/ios/Packages/Domain/Tests/DomainTests")):
            os.makedirs(path)
        self.write("repo/ios/Packages/Domain/Package.swift", "// swift-tools-version: 6.2\n")
        for name in ("tsan_unit_tests.sh", "gate_unit_tests.sh", "make_gate_simulator.sh", "build_in_checkout.sh", "ios_project.sh", "package_tests.py",
                     "audio_output_probe.py", "end_session.py", "sanitizer_crash.py", "nightly_summary.py"):
            shutil.copy(os.path.join(TOOLS, name), tools)
        in_memory = "proofs/cases/app/settings-in-memory.sh"  # package_tests.py starts Swift through it
        os.makedirs(os.path.dirname(os.path.join(self.folder, "repo", in_memory)))
        shutil.copy(os.path.join(TOOLS, "..", "..", in_memory), os.path.join(self.folder, "repo", in_memory))
        for name, text in (("xcodebuild", XCODEBUILD), ("xcrun", XCRUN_WITH_BUNDLES), ("xcrun-devices", XCRUN), ("caffeinate", CAFFEINATE),
                           ("afplay", "#!/bin/sh\n"), ("swift", SWIFT)):
            os.chmod(self.write(f"bin/{name}", text), 0o755)
        self.write("fake/devices", "00000000-0000-0000-0000-000000000001 PL-gate iPhone 18 Pro\n")
        self.write("fake/started", "")
        for number, events in enumerate(runs, start=1):
            log, bundle, reports = left_behind(events)
            os.makedirs(os.path.join(fake, "runs", str(number)))
            self.write(f"fake/runs/{number}/log", log)
            self.write(f"fake/runs/{number}/status", "65" if bundle["failedTests"] else "0")
            self.write(f"fake/runs/{number}/summary.json", json.dumps(bundle))
            if PACKAGE in events:
                self.write(f"fake/runs/{number}/package-fails", "")
            for pid, stack in reports.items():
                self.write(f"fake/runs/{number}/PraiseLineup-{number}-{pid}.ips", saved_report(pid, stack))
        self.env = dict(os.environ, HOME=os.path.join(self.folder, "home"), FAKE=fake, TMPDIR=os.path.join(self.folder, "tmp"),
                        PATH=os.path.join(self.folder, "bin") + ":" + os.environ["PATH"])

    def write(self, name, text):
        path = os.path.join(self.folder, name)
        with open(path, "w") as f:
            f.write(text)
        return path

    def run(self, bundle=True):
        """Runs the stage; self.row is the full run's row for it, self.started how many times it ran the app's tests."""
        path = os.path.join(self.folder, "tsan-app.xcresult")
        done = subprocess.run(["sh", "ios/Tools/tsan_unit_tests.sh", *(["-resultBundlePath", path] if bundle else [])],
                              cwd=os.path.join(self.folder, "repo"), env=self.env, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, timeout=120)
        self.status, self.output = done.returncode, done.stdout
        log = self.write("tsan-app.log", done.stdout)
        out = subprocess.run([sys.executable, "-I", os.path.join(TOOLS, "nightly_summary.py"), "script", "App unit tests, Thread Sanitizer", log,
                              str(self.status), *([path] if bundle else [])], env=self.env, capture_output=True, text=True, check=True).stdout
        self.row = out.rstrip("\n").split("\t")
        with open(os.path.join(self.folder, "fake/started")) as f:
            self.started = len(f.readlines())
        self.bundles = sorted(name for name in os.listdir(self.folder) if name.endswith(".xcresult"))
        shutil.rmtree(self.folder, ignore_errors=True)
        return self


class OneRun(unittest.TestCase):
    """Rule 1, over every set of the events above in one run (a package's test never reaches sanitizer_crash.py; WholeStage has it)."""

    def test_a_run_is_run_again_only_when_all_that_failed_is_the_sanitizers_crash_in_alloc_block(self):
        events = [event for event in EVENTS if event != PACKAGE]
        cases = [set(some) for size in range(len(events) + 1) for some in itertools.combinations(events, size)]
        self.assertEqual(len(cases), 2048)
        for case in cases:
            log, bundle, reports = left_behind(case)
            with tempfile.TemporaryDirectory() as tmp, self.subTest(sorted(case)):
                path = os.path.join(tmp, "run.log")
                with open(path, "w") as f:
                    f.write(log)
                for pid, stack in reports.items():
                    with open(os.path.join(tmp, f"PraiseLineup-{pid}.ips"), "w") as f:
                        f.write(saved_report(pid, stack))
                self.assertEqual(self.why(path, bundle, tmp) == "", bool(case) and case <= CRASH_ONLY, self.why(path, bundle, tmp))

    def why(self, log, bundle, reports):
        real, folder = subprocess.run, sanitizer_crash.REPORTS
        sanitizer_crash.REPORTS = reports
        sanitizer_crash.subprocess.run = lambda *_, **__: subprocess.CompletedProcess([], 0, json.dumps(bundle), "")
        try:
            return sanitizer_crash.why_it_stands(log, "tsan-app.xcresult")
        finally:
            sanitizer_crash.subprocess.run, sanitizer_crash.REPORTS = real, folder


class WholeStage(unittest.TestCase):
    """Rule 2, over every order of up to three runs through the real scripts."""

    def test_the_stage_passes_only_when_its_last_run_is_clean_and_those_before_it_only_crashed_in_alloc_block(self):
        standing = [event for event in EVENTS if event not in CRASH_ONLY]
        cases = [[{ALLOC}] * crashed + [events] for crashed in range(3) for events in (set(), *({event} for event in standing))]
        cases += [[{ALLOC, event}] for event in standing] + [[{ALLOC}] * 3]
        # A run past the one that should be the last is clean, so running on by mistake shows as a pass.
        with ThreadPoolExecutor(4) as pool:
            stages = list(pool.map(lambda case: Stage([*case, set(), set()]).run(), cases))
        for case, stage in zip(cases, stages):
            with self.subTest([sorted(events) for events in case]):
                self.assertEqual(stage.started, len(case), stage.output)
                self.assertEqual(stage.row[1], "failed" if case[-1] else "passed", stage.row)
                self.assertEqual(stage.status == 0, case[-1] <= {REPORTED_RACE}, stage.output)

    def test_a_stage_that_ran_again_counts_the_last_run_and_names_the_bug(self):
        stage = Stage([{ALLOC}, set()]).run()
        self.assertEqual(stage.row[1:5], ["passed", "1739", "0", "15"], stage.output)
        self.assertIn("llvm-project pull request 210716", stage.row[5])
        self.assertEqual(stage.bundles, ["tsan-app-sanitizer-crash-1.xcresult", "tsan-app.xcresult"])
        with tempfile.NamedTemporaryFile("w", suffix=".tsv") as rows:
            rows.write("\t".join(stage.row) + "\n")
            rows.flush()
            text = subprocess.run([sys.executable, "-I", os.path.join(TOOLS, "nightly_summary.py"), "report", rows.name, "abc1234", "stamp", "/run"],
                                  capture_output=True, text=True, check=True).stdout
        self.assertIn("All stages passed.", text)
        self.assertIn("MetaMap::AllocBlock", text)
        self.assertNotIn("No test was retried", text)

    def test_a_run_is_run_again_when_xcodebuild_failed_no_test_for_the_sanitizers_crash(self):
        stage = Stage([{ALLOC_UNHEARD}, set()]).run()
        self.assertEqual((stage.row[1], stage.status, stage.started), ("passed", 0, 2), stage.output)

    def test_a_crash_of_the_app_fails_a_run_without_a_result_bundle_too(self):
        stage = Stage([{TRAP_UNHEARD}, set()]).run(bundle=False)
        self.assertEqual((stage.row[1], stage.started), ("failed", 1), stage.output)

    def test_a_crash_report_from_before_the_run_does_not_count(self):
        stage = Stage([{ALLOC_UNSAVED}, set()])
        old = os.path.join(stage.reports, "PraiseLineup-2026-12-01-020000.ips")
        with open(old, "w") as f:
            f.write(saved_report(55427 + EVENTS.index(ALLOC_UNSAVED), ALLOC_BLOCK))
        os.utime(old, (1_764_550_800, 1_764_550_800))
        self.assertEqual((stage.run().row[1], stage.started), ("failed", 1), stage.output)

    def test_a_run_without_a_result_bundle_is_not_run_again(self):
        stage = Stage([{ALLOC}, set()]).run(bundle=False)
        self.assertEqual((stage.status, stage.started), (65, 1), stage.output)


if __name__ == "__main__":
    unittest.main()
