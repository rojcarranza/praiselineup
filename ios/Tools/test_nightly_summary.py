#!/usr/bin/env python3
"""Tests for how nightly_summary.py reads a Thread Sanitizer stage's log.

Intent (the nightly run passes every stage, or each stage that still fails has a known cause): the app unit tests under the
Thread Sanitizer passed every night, yet the stage read as failed, its detail the xcodebuild command line. The summary took
any line holding the word ThreadSanitizer for a race report, and xcodebuild prints its own command, with
-enableThreadSanitizer YES, at the top of the log. A race report is a line the sanitizer writes, each with
"ThreadSanitizer:" in it; a report still fails the stage, even when the tests passed and xcodebuild exited 0.

The logs below are excerpts of real ones: the clean night of 18 November 2026, and the report the sanitizer wrote for a race in
the app's unit tests, from a probe test (eight threads add to one number with no lock) run once on an iPhone simulator and not
kept; its folder names are cut. Run with: python3 ios/Tools/test_nightly_summary.py
"""

import os
import subprocess
import sys
import tempfile
import unittest

SUMMARY = os.path.join(os.path.dirname(os.path.abspath(__file__)), "nightly_summary.py")

# The top and the end of tsan-app.log of the run of 18 November 2026, which passed 814 tests and skipped 8.
CLEAN_NIGHT = """Command line invocation:
    /Applications/Xcode.app/Contents/Developer/usr/bin/xcodebuild -project ios/PraiseLineup.xcodeproj -scheme PraiseLineup -destination "platform=iOS Simulator,id=6AFF4662-3BE2-40E2-A325-A950253761A3" "-only-testing:PraiseLineupTests" -enableThreadSanitizer YES test

Resolve Package Graph
Test Suite 'WordFilterTests' passed at 2026-11-18 5:29:10.353 AM.
\t Executed 3 tests, with 0 failures (0 unexpected) in 0.004 (0.006) seconds
Test Suite 'PraiseLineupTests.xctest' passed at 2026-11-18 5:29:10.354 AM.
\t Executed 779 tests, with 8 tests skipped and 0 failures (0 unexpected) in 551.536 (552.152) seconds
Test Suite 'All tests' passed at 2026-11-18 5:29:10.355 AM.
\t Executed 779 tests, with 8 tests skipped and 0 failures (0 unexpected) in 551.536 (552.155) seconds
◇ Test run started.
✔ Test run with 43 tests in 9 suites passed after 30.729 seconds.

** TEST SUCCEEDED **
"""

RACE_REPORT = """==================
WARNING: ThreadSanitizer: data race (pid=76935)
  Read of size 8 at 0x00010e93dcf0 by thread T12:
    #0 closure #1 @Sendable (Swift.Int) -> () in PraiseLineupTests.RaceProbeTests.testEightThreadsAddToOneNumberWithNoLock() -> () <null> (PraiseLineupTests:arm64+0x530f6c)
    #1 partial apply forwarder for closure #1 @Sendable (Swift.Int) -> () in PraiseLineupTests.RaceProbeTests.testEightThreadsAddToOneNumberWithNoLock() -> () <null> (PraiseLineupTests:arm64+0x530fec)
    #2 partial apply forwarder for reabstraction thunk helper from @callee_guaranteed (@unowned Swift.Int) -> () to @escaping @callee_guaranteed (@unowned Swift.Int) -> () <null> (libswiftDispatch.dylib:arm64+0x16e4)
    #3 _dispatch_client_callout2 <null> (libdispatch.dylib:arm64+0x1bfc8)

  Previous write of size 1 at 0x00010e93dcf0 by thread T6:
    #0 closure #1 @Sendable (Swift.Int) -> () in PraiseLineupTests.RaceProbeTests.testEightThreadsAddToOneNumberWithNoLock() -> () <null> (PraiseLineupTests:arm64+0x530f90)
    #1 partial apply forwarder for closure #1 @Sendable (Swift.Int) -> () in PraiseLineupTests.RaceProbeTests.testEightThreadsAddToOneNumberWithNoLock() -> () <null> (PraiseLineupTests:arm64+0x530fec)
    #2 partial apply forwarder for reabstraction thunk helper from @callee_guaranteed (@unowned Swift.Int) -> () to @escaping @callee_guaranteed (@unowned Swift.Int) -> () <null> (libswiftDispatch.dylib:arm64+0x16e4)
    #3 _dispatch_client_callout2 <null> (libdispatch.dylib:arm64+0x1bfc8)

  Location is heap block of size 24 at 0x00010e93dce0 allocated by main thread:
    #0 malloc <null> (libclang_rt.tsan_iossim_dynamic.dylib:arm64+0x61c3c)
    #1 _malloc_type_malloc_outlined <null> (libsystem_malloc.dylib:arm64+0xf958)
    #2 PraiseLineupTests.RaceProbeTests.testEightThreadsAddToOneNumberWithNoLock() -> () <null> (PraiseLineupTests:arm64+0x530bf0)
    #3 @objc PraiseLineupTests.RaceProbeTests.testEightThreadsAddToOneNumberWithNoLock() -> () <null> (PraiseLineupTests:arm64+0x53117c)
    #4 __invoking___ <null> (CoreFoundation:arm64+0x14483c)
    #5 __debug_main_executable_dylib_entry_point <null> (PraiseLineup.debug.dylib:arm64+0x136e48)
    #6 dyld-internal <null> (dyld:arm64+0x1034c)

  Thread T12 (tid=11977982, running) is a GCD worker thread

  Thread T6 (tid=11977897, running) is a GCD worker thread

SUMMARY: ThreadSanitizer: data race (<simulator app folder>/PraiseLineup.app/PlugIns/PraiseLineupTests.xctest/PraiseLineupTests:arm64+0x530f6c) in closure #1 @Sendable (Swift.Int) -> () in PraiseLineupTests.RaceProbeTests.testEightThreadsAddToOneNumberWithNoLock() -> ()+0x1b0
==================
"""


def stage_row(log_text, status=0):
    with tempfile.NamedTemporaryFile("w", suffix=".log", delete=False) as log:
        log.write(log_text)
    try:
        out = subprocess.run([sys.executable, "-I", SUMMARY, "script", "App unit tests, Thread Sanitizer", log.name, str(status)],
                             capture_output=True, text=True, check=True).stdout
    finally:
        os.unlink(log.name)
    name, result, passed, failed, skipped, detail = out.rstrip("\n").split("\t")
    return result, int(passed), int(failed), int(skipped), detail


class ThreadSanitizerStage(unittest.TestCase):
    def test_a_clean_night_passes_though_the_command_line_names_the_sanitizer(self):
        result, passed, failed, skipped, detail = stage_row(CLEAN_NIGHT)
        self.assertEqual((result, passed, failed, skipped), ("passed", 814, 0, 8), detail)
        self.assertEqual(detail, "")

    def test_a_race_report_fails_the_stage_though_every_test_passed(self):
        log = CLEAN_NIGHT.replace("◇ Test run started.", RACE_REPORT + "◇ Test run started.")
        result, passed, failed, _, detail = stage_row(log)
        self.assertEqual((result, passed, failed), ("failed", 814, 0))
        self.assertIn("WARNING: ThreadSanitizer: data race", detail)
        self.assertNotIn("-enableThreadSanitizer", detail, "the command line is not a race report")


if __name__ == "__main__":
    unittest.main()
