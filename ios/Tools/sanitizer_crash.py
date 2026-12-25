#!/usr/bin/env python3
"""Says whether a run of the app's tests under the Thread Sanitizer failed only because the sanitizer itself crashed:

    python3 ios/Tools/sanitizer_crash.py <the run's log> <its result bundle>

Exit status 0 means it did, so tsan_unit_tests.sh runs every test again; 1 means the failure stands, with the reason printed.

The bug is Apple's, not the app's. The sanitizer's mach_vm_deallocate frees large memory first and clears its own table for it
afterwards, so another thread that is given the same memory in between faults in __tsan::MetaMap::AllocBlock. On 24 December 2026 that
failed one of 1,740 tests, while Core ML loaded the text recognition model. LLVM fixed it on 21 July 2026 in llvm-project pull request
210716; Xcode 27.3 does not have it. Remove this file and the loop in tsan_unit_tests.sh once Xcode's sanitizer has it: LLVM's own test for
the fix, compiler-rt/test/tsan/Darwin/mach_vm_deallocate_race.c, built with `xcrun clang -fsanitize=thread`, crashes on a library without
it and prints "Done." on one with it. Keep gate_unit_tests.sh's check for a process that died in a run xcodebuild passed: it is about the app.

The crashed function comes from the stack the sanitizer writes to the log. Its report of the crash can crash too, and the log of 24 December
stops before the stack: then it comes from the crash report the Mac saved, which it does not do for every crash. Every doubt leaves the
failure standing: no stack in either, a crash or a failed test the sanitizer reported no crash for, a race report beside it.
"""

import glob
import json
import os
import re
import subprocess
import sys

# The line that ends the log of a run this script tells tsan_unit_tests.sh to run again. nightly_summary.py takes the result from what follows
# the last one.
FOUND = ("The Thread Sanitizer crashed in its own MetaMap::AllocBlock, a bug in Xcode that llvm-project pull request 210716 fixes "
         "(https://github.com/llvm/llvm-project/pull/210716).")
REPORTS = os.path.expanduser("~/Library/Logs/DiagnosticReports")
SEGV = "ERROR: ThreadSanitizer: SEGV on unknown address"
CRASHED = re.compile(rf"==(\d+)=={SEGV}")
# What the sanitizer writes about a crash. Any other line with "ThreadSanitizer:" in it is a report about the code under test.
CRASH_LINE = re.compile(rf"ThreadSanitizer:DEADLYSIGNAL|==\d+=={SEGV}|SUMMARY: ThreadSanitizer: SEGV ")
RESTART = "Restarting after unexpected exit, crash, or test timeout"


def crash_report(pid, since):
    """The newest report the Mac saved of the app's process pid since the run began, or None. Process numbers come round again."""
    found = []
    for path in glob.glob(os.path.join(REPORTS, "PraiseLineup-*.ips")):
        try:
            written = os.path.getmtime(path)
            with open(path) as f:
                f.readline()  # a line naming the app, then the report itself as JSON
                report = json.load(f)
        except (OSError, ValueError):
            continue
        if written >= since and report.get("pid") == pid:
            found.append((written, report))
    return max(found, key=lambda each: each[0])[1] if found else None


def function_in_log(text, pid):
    """The library and function at the top of the stack the sanitizer wrote for process pid's crash; empty when it wrote none."""
    after = text.split(f"=={pid}=={SEGV}", 1)[1].split(SEGV)[0]
    # A frame it could not name is an address, "#0 0x0001035c0500 (...)", which says no more than no stack.
    top = re.search(r"^ *#0 (?!0x)(\S.*) \((\S+?):\w+\+0x[0-9a-f]+\)", after, re.MULTILINE)
    return (top.group(2), top.group(1)) if top else ("", "")


def function_in_report(report):
    """The library and function the crashed thread was in when the signal came: the frame under the signal handler's, `_sigtramp`."""
    frames = report["threads"][report["faultingThread"]]["frames"]
    # The innermost frame comes first. A crash while the sanitizer reported the first one puts a second handler above, so the last wins.
    crashed = None
    for handler, under in zip(frames, frames[1:]):
        if handler.get("symbol") == "_sigtramp":
            crashed = under
    if crashed is None:
        return "", ""
    return report["usedImages"][crashed["imageIndex"]].get("name", ""), crashed.get("symbol", "")


def why_it_stands(log, bundle):
    """Why the run's failure is not only the sanitizer's own crash; empty when it is."""
    with open(log, errors="replace") as f:
        text = f.read()
    for line in text.splitlines():
        if "ThreadSanitizer:" in CRASH_LINE.sub("", line):
            return f"the sanitizer reported: {line.strip()[:200]}"
    out = subprocess.run(["xcrun", "xcresulttool", "get", "test-results", "summary", "--path", bundle, "--compact"],
                         capture_output=True, text=True)
    if out.returncode != 0:
        return "the result bundle cannot be read"
    result = json.loads(out.stdout)
    failures = result.get("testFailures", [])
    for failure in failures:
        if not failure.get("failureText", "").startswith("Crash: PraiseLineup"):
            return f"{failure.get('testIdentifierString', 'a test')} failed: {failure.get('failureText', '')[:200]}"
    pids = sorted({int(pid) for pid in CRASHED.findall(text)})
    # Fewer failed tests than crashes is no doubt: a process that dies before xcodebuild heard which test had started fails none, and
    # xcodebuild runs that test again. More of either than the crashes is one the sanitizer did not report, such as a Swift trap.
    if not pids or len(failures) != result.get("failedTests") or max(len(failures), text.count(RESTART)) > len(pids):
        return (f"{result.get('failedTests')} failed tests and {text.count(RESTART)} restarts of the test process "
                f"against {len(pids)} crashes the sanitizer reported")
    for pid in pids:
        library, function = function_in_log(text, pid)
        if not function:
            report = crash_report(pid, os.stat(log).st_birthtime)
            if report is None:
                return f"process {pid} left no stack in the log, and the Mac saved no crash report of it"
            library, function = function_in_report(report)
        if not (library.startswith("libclang_rt.tsan_") and function.startswith("__tsan::MetaMap::AllocBlock(")):
            return f"process {pid} crashed in {function or 'an unnamed function'} of {library or 'an unnamed library'}"
    return ""


if __name__ == "__main__":
    why = why_it_stands(sys.argv[1], sys.argv[2])
    if why:
        print(f"Not only the sanitizer's own crash, so the failure stands: {why}")
        sys.exit(1)
    print(FOUND)
