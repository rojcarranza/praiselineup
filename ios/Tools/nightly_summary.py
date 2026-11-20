"""Reads xcodebuild's .xcresult bundles for the nightly run (nightly_ui_tests.sh) and writes its result.

  nightly_summary.py row <name> <xcresult> <log> <xcodebuild exit status> <expected passed or 0>   prints one tab-separated row
  nightly_summary.py script <name> <log> <exit status> [<xcresult>]                                 prints one row, from a script's own log
  nightly_summary.py report <rows file> <commit> <stamp> <run folder>                              prints summary.md
  nightly_summary.py overall <rows file>                                                           prints passed or failed

A row is: name, status (passed, failed, not run), passed, failed, skipped, detail. A stage passes only when xcodebuild exited 0, no
test failed, at least one test passed and, where a count is expected (a journey phase), exactly that many passed and none was skipped.
"""
import json
import subprocess
import sys


def summary(path):
    out = subprocess.run(["xcrun", "xcresulttool", "get", "test-results", "summary", "--path", path, "--compact"],
                         capture_output=True, text=True)
    return json.loads(out.stdout) if out.returncode == 0 and out.stdout.strip() else None


def failure_lines(s):
    return [f"{f.get('testName', '?')}: {f.get('failureText', '')}".replace("\t", " ").replace("\n", " ")
            for f in s.get("testFailures", [])]


def row(name, path, log, status, expected):
    s = summary(path)
    status, expected = int(status), int(expected)
    if s is None:
        tail = ""
        try:
            tail = "; ".join(l.strip() for l in open(log, errors="replace").read().splitlines()[-3:] if l.strip())
        except OSError:
            pass
        if "stopped after" in tail or "BUILD INTERRUPTED" in tail:
            tail = "the stage hit its time limit and was stopped; " + tail
        return [name, "failed", 0, 0, 0, f"no test result (xcodebuild exit {status}): {tail}"[:400]]
    passed, failed, skipped = s.get("passedTests", 0), s.get("failedTests", 0), s.get("skippedTests", 0)
    failures = failure_lines(s)
    # expected: 0 any number passed, -1 all that ran must run (none skipped), N exactly N passed and none skipped
    ok = status == 0 and failed == 0 and passed > 0 and (expected == 0 or skipped == 0 and (expected == -1 or passed == expected))
    detail = " | ".join(failures[:8])
    if len(failures) > 8:
        detail += f" | and {len(failures) - 8} more"
    if not ok and not detail:
        detail = f"xcodebuild exit {status}, {passed} passed of {expected or 'any'} expected"
    return [name, "passed" if ok else "failed", passed, failed, skipped, detail]


def script_row(name, log, status, path=None):
    """A script that runs the tests itself (the Thread Sanitizer runs): read its log. A race report fails the stage even at exit 0.

    When the script ran xcodebuild with a result bundle (the app's run), the counts and the failed tests come from the bundle. The log's
    "Executed N tests" line covers only the last test process: a test whose process a race report ended starts a new one ("Restarting
    after unexpected exit, crash, or test timeout"), and the tests of every earlier process, the ended one included, are not in it.
    On 20 November 2026 the log read 1098 passed and 0 failed where the bundle read 1103 passed and 2 failed, both crashed."""
    import re
    text = open(log, errors="replace").read() if log else ""
    passed = 0
    xc = re.findall(r"Executed (\d+) tests?, with (?:(\d+) tests? skipped and )?(\d+) failures?", text)
    skipped = int(xc[-1][1] or 0) if xc else 0
    failed = int(xc[-1][2]) if xc else 0
    if xc:
        passed += int(xc[-1][0]) - skipped - failed
    for n, outcome in re.findall(r"Test run with (\d+) tests?.*?\b(passed|failed)\b", text):
        passed, failed = (passed + int(n), failed) if outcome == "passed" else (passed, failed + int(n))
    s = summary(path) if path else None
    failures = []
    if s is not None:
        passed, failed, skipped = s.get("passedTests", 0), s.get("failedTests", 0), s.get("skippedTests", 0)
        failures = failure_lines(s)
    # A race report reads "WARNING: ThreadSanitizer: data race", "SUMMARY: ThreadSanitizer: ..." and "ThreadSanitizer: reported N warnings".
    # The bare word is not one: xcodebuild prints its own command line, whose -enableThreadSanitizer YES failed every clean night.
    races = [l.strip() for l in text.splitlines() if "ThreadSanitizer:" in l]
    ok = int(status) == 0 and not races and failed == 0 and passed > 0
    detail = ""
    if not ok:
        bad = failures[:4] + races[:4] + [l.strip() for l in text.splitlines() if "error:" in l][:4]
        if "stopped after" in text:
            bad.insert(0, "the stage hit its time limit and was stopped")
        detail = (" | ".join(bad) or f"exit {status}, {passed} passed")[:500]
    return [name, "passed" if ok else "failed", passed, failed, skipped, detail]


def read_rows(path):
    return [line.rstrip("\n").split("\t") for line in open(path) if line.strip()]


def overall(rows):
    return "passed" if rows and all(r[1] == "passed" for r in rows) else "failed"


def verdict(rows, bad):
    """No row means no stage finished (a run stopped by a signal, or one that ran nothing): that is a failure, never a pass."""
    if not rows:
        return "No stage finished: the run stopped before it recorded any result; see run.log."
    return "All stages passed." if not bad else f"{len(bad)} of {len(rows)} stages failed."


def report(rows, commit, stamp, run):
    bad = [r for r in rows if r[1] != "passed"]
    lines = [f"Nightly {overall(rows)}: {commit}, {stamp}",
             "", verdict(rows, bad), "",
             "| Stage | Result | Passed | Failed | Skipped |", "| --- | --- | --- | --- | --- |"]
    lines += [f"| {r[0]} | {r[1]} | {r[2]} | {r[3]} | {r[4]} |" for r in rows]
    for r in rows:
        if r[1] != "passed" or r[0].startswith("Speed:"):   # a passing speed stage still shows its numbers
            lines += ["", f"**{r[0]}**: {r[5]}"]
    skipped = sum(int(r[4]) for r in rows)
    lines += ["", f"Skipped tests are not passes: {skipped} skipped. No test was retried.", f"Logs and result bundles: {run}"]
    return "\n".join(lines)


if __name__ == "__main__":
    cmd, args = sys.argv[1], sys.argv[2:]
    if cmd == "row":
        print("\t".join(str(c) for c in row(*args)))
    elif cmd == "script":
        print("\t".join(str(c) for c in script_row(*args)))
    elif cmd == "report":
        print(report(read_rows(args[0]), *args[1:]))
    elif cmd == "overall":
        print(overall(read_rows(args[0])))
