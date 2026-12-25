#!/usr/bin/env python3
"""Tests for how nightly_summary.py reads a stage's log: the Thread Sanitizer stages and a Mac smoke check that did not run.

Intent (the nightly run passes every stage, or each stage that still fails has a known cause): the app unit tests under the
Thread Sanitizer passed every night, yet the stage read as failed, its detail the xcodebuild command line. The summary took
any line holding the word ThreadSanitizer for a race report, and xcodebuild prints its own command, with
-enableThreadSanitizer YES, at the top of the log. A race report is a line the sanitizer writes, each with
"ThreadSanitizer:" in it; a report still fails the stage, even when the tests passed and xcodebuild exited 0.

Intent (a stage's Failed count includes every test xcodebuild lists under Failing tests): on 20 November 2026 two race reports
each ended the test process, and xcodebuild listed both tests under "Failing tests:". The row read 1098 passed and 0 failed, from
the log's last "Executed N tests" line, which covers only the last test process. The stage now keeps its result bundle and takes
its counts from it, as the other xcodebuild stages do.

Intent (praiselineup issue 1290): when mac_smoke.py ends with exit 3, "not run", the summary shows the check's reason, not only
"exit 3", which made a Mac with no signing profile read as a failed test. The stage still fails the night.

The logs below are excerpts of real ones: the clean night of 18 November 2026, the report the sanitizer wrote for a race in
the app's unit tests, from a probe test (eight threads add to one number with no lock) run once on an iPhone simulator and not
kept, and the night of 20 November 2026 with its result bundle's summary; their folder names are cut.
Run with: python3 ios/Tools/test_nightly_summary.py
"""

import json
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


# tsan-app.log of the run of 20 November 2026: the first two test processes, each ended by a race report in the test helper
# StubServer, and the end of the third, which ran the rest. xcodebuild exited 65.
CRASHED_NIGHT = """Command line invocation:
    /Applications/Xcode.app/Contents/Developer/usr/bin/xcodebuild -project ios/PraiseLineup.xcodeproj -scheme PraiseLineup -destination "platform=iOS Simulator,id=D37E3518-5796-47A5-BBBA-55B949582CA2" "-only-testing:PraiseLineupTests" -enableThreadSanitizer YES test

Test Suite 'All tests' started at 2026-11-20 2:56:47.199 AM.
Test Suite 'PraiseLineupTests.xctest' started at 2026-11-20 2:56:47.200 AM.
Test Suite 'AccountTests' started at 2026-11-20 2:56:47.201 AM.
Test Case '-[PraiseLineupTests.AccountTests testALaunchRefreshDoesNotDropAGroupJoinedWhileItWaited]' passed (0.037 seconds).
Test Case '-[PraiseLineupTests.AccountTests testALaunchRefreshDoesNotSignAPersonBackInAfterTheySignedOut]' started.
==================
WARNING: ThreadSanitizer: Swift access race (pid=45206)
  Read of size 8 at 0x000113804478 by thread T5:
    #0 (3) suspend resume partial function for static PraiseLineupTests.StubServer.waitUntilHeld(Swift.String) async -> () <null> (PraiseLineupTests:arm64+0x210b0)

SUMMARY: ThreadSanitizer: Swift access race (<simulator app folder>/PraiseLineup.app/PlugIns/PraiseLineupTests.xctest/PraiseLineupTests:arm64+0x210b0) in (3) suspend resume partial function for static PraiseLineupTests.StubServer.waitUntilHeld(Swift.String) async -> ()+0x110
==================

Restarting after unexpected exit, crash, or test timeout; summary will include totals from previous launches.

Test Suite 'Selected tests' started at 2026-11-20 2:57:06.333 AM.
Test Suite 'PraiseLineupTests.xctest' started at 2026-11-20 2:57:06.335 AM.
Test Suite 'AccountTests' started at 2026-11-20 2:57:06.335 AM.
Test Case '-[PraiseLineupTests.AccountTests testALaunchRefreshDoesNotSwitchBackAGroupOpenedWhileItWaited]' passed (6.019 seconds).
Test Case '-[PraiseLineupTests.AccountTests testALaunchRefreshsLateRefusalDoesNotSignOutTheNextSession]' started.
==================
WARNING: ThreadSanitizer: Swift access race (pid=45727)

SUMMARY: ThreadSanitizer: Swift access race (<simulator app folder>/PraiseLineup.app/PlugIns/PraiseLineupTests.xctest/PraiseLineupTests:arm64+0x210b0) in (3) suspend resume partial function for static PraiseLineupTests.StubServer.waitUntilHeld(Swift.String) async -> ()+0x110
==================

Restarting after unexpected exit, crash, or test timeout; summary will include totals from previous launches.

Test Suite 'Selected tests' started at 2026-11-20 2:57:19.304 AM.
Test Suite 'PraiseLineupTests.xctest' passed at 2026-11-20 3:07:06.734 AM.
\t Executed 1040 tests, with 1 test skipped and 0 failures (0 unexpected) in 586.759 (587.428) seconds
Test Suite 'Selected tests' passed at 2026-11-20 3:07:06.735 AM.
\t Executed 1040 tests, with 1 test skipped and 0 failures (0 unexpected) in 586.759 (587.431) seconds
◇ Test run started.
✔ Test run with 59 tests in 10 suites passed after 34.836 seconds.

Failing tests:
\tAccountTests.testALaunchRefreshDoesNotSignAPersonBackInAfterTheySignedOut()
\tAccountTests.testALaunchRefreshsLateRefusalDoesNotSignOutTheNextSession()

** TEST FAILED **
"""

# What `xcrun xcresulttool get test-results summary --compact` read from that night's result bundle, with the fields the summary
# does not read left out.
CRASHED_NIGHT_BUNDLE = {
    "environmentDescription": "PraiseLineup · Built with macOS 27.2.1", "expectedFailures": 0, "failedTests": 2, "passedTests": 1103,
    "result": "Failed", "skippedTests": 1, "title": "Test - PraiseLineup", "totalTestCount": 1106,
    "testFailures": [
        {"failureText": "Crash: PraiseLineup", "targetName": "PraiseLineupTests", "testIdentifier": 5,
         "testIdentifierString": "AccountTests/testALaunchRefreshDoesNotSignAPersonBackInAfterTheySignedOut()",
         "testName": "testALaunchRefreshDoesNotSignAPersonBackInAfterTheySignedOut()"},
        {"failureText": "Crash: PraiseLineup", "targetName": "PraiseLineupTests", "testIdentifier": 7,
         "testIdentifierString": "AccountTests/testALaunchRefreshsLateRefusalDoesNotSignOutTheNextSession()",
         "testName": "testALaunchRefreshsLateRefusalDoesNotSignOutTheNextSession()"},
    ],
}

# xcrun in place of the real one: xcresulttool answers with $PL_SUMMARY_JSON for a result bundle that is there, and fails for one
# that is not, as the real one does.
XCRUN = """#!/bin/sh
[ "$1" = xcresulttool ] || exit 1
while [ $# -gt 0 ]; do [ "$1" = --path ] && bundle=$2; shift; done
[ -d "${bundle:-}" ] || { echo "Error: the result bundle could not be opened" >&2; exit 1; }
cat "$PL_SUMMARY_JSON"
"""


def stage_row(log_text, status=0, bundle=None):
    """The row the summary writes for the stage. bundle, when given, is the summary its result bundle holds."""
    with tempfile.TemporaryDirectory() as tmp:
        log = os.path.join(tmp, "tsan-app.log")
        with open(log, "w") as f:
            f.write(log_text)
        args = [sys.executable, "-I", SUMMARY, "script", "App unit tests, Thread Sanitizer", log, str(status)]
        env = dict(os.environ)
        if bundle is not None:
            os.mkdir(os.path.join(tmp, "bin"))
            xcrun = os.path.join(tmp, "bin", "xcrun")
            with open(xcrun, "w") as f:
                f.write(XCRUN)
            os.chmod(xcrun, 0o755)
            os.mkdir(os.path.join(tmp, "tsan-app.xcresult"))
            with open(os.path.join(tmp, "summary.json"), "w") as f:
                json.dump(bundle, f)
            env.update(PATH=os.path.join(tmp, "bin") + ":" + env["PATH"], PL_SUMMARY_JSON=os.path.join(tmp, "summary.json"))
            args.append(os.path.join(tmp, "tsan-app.xcresult"))
        out = subprocess.run(args, capture_output=True, text=True, check=True, env=env).stdout
    name, result, passed, failed, skipped, detail = out.rstrip("\n").split("\t")
    return result, int(passed), int(failed), int(skipped), detail


# mac-smoke.log of the nightly runs of 22, 23 and 25 December 2026, whole: the check ended before it built the app, with exit 3.
MAC_NOT_RUN = "Mac smoke check not run: no wildcard development profile matches an Apple Development certificate in the keychain\n"


class MacSmokeStage(unittest.TestCase):
    def test_a_check_that_did_not_run_says_why(self):
        with tempfile.TemporaryDirectory() as tmp:
            log = os.path.join(tmp, "mac-smoke.log")
            with open(log, "w") as out:
                out.write(MAC_NOT_RUN)
            row = subprocess.run([sys.executable, SUMMARY, "archive", "Mac smoke check", log, "3"],
                                 capture_output=True, text=True, check=True).stdout.rstrip("\n").split("\t")
        self.assertEqual(row, ["Mac smoke check", "failed", "0", "1", "0",
                               "not run: no wildcard development profile matches an Apple Development certificate in the keychain"])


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

    def test_a_test_whose_process_a_race_report_ended_counts_as_failed(self):
        result, passed, failed, skipped, detail = stage_row(CRASHED_NIGHT, status=65, bundle=CRASHED_NIGHT_BUNDLE)
        self.assertEqual((result, passed, failed, skipped), ("failed", 1103, 2, 1), detail)
        for test in ("testALaunchRefreshDoesNotSignAPersonBackInAfterTheySignedOut", "testALaunchRefreshsLateRefusalDoesNotSignOutTheNextSession"):
            self.assertIn(test, detail)
        self.assertIn("WARNING: ThreadSanitizer: Swift access race", detail)


if __name__ == "__main__":
    unittest.main()
