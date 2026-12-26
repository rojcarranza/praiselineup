"""Reads xcodebuild's .xcresult bundles for the nightly run (nightly_ui_tests.sh) and writes its result.

  nightly_summary.py row <name> <xcresult> <log> <xcodebuild exit status> <expected passed or 0>   prints one tab-separated row
  nightly_summary.py script <name> <log> <exit status> [<xcresult>]                                 prints one row, from a script's own log
  nightly_summary.py report <rows file> <commit> <stamp> <run folder> [<failures.tsv> [<range>]]  prints summary.md
  nightly_summary.py overall <rows file>                                                           prints passed or failed
  nightly_summary.py failures <rows file> <failures.tsv>                                           completes failures.tsv with a line for each failed stage that named no test
  nightly_summary.py slug <remote url>                                                              prints owner/repo of a GitHub address, nothing for another
  nightly_summary.py inbox-note <failures.tsv> <commit> <issue> <run folder>                       prints the words of the note that tells the first mate of a failed run
  nightly_summary.py status <rows file> <owner/repo> <full commit> <target url>                    puts the run's commit status on that commit (gh-axi api)

A row is: name, status (passed, failed, not run), passed, failed, skipped, detail. A stage passes only when xcodebuild exited 0, no
test failed, at least one test passed and, where a count is expected (a journey phase), exactly that many passed and none was skipped.
No stage that runs xcodebuild passes when its log shows a test process that died (crashed_uncounted), whatever xcodebuild exited with.
"""
import json
import os
import subprocess
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from sanitizer_crash import FOUND as SANITIZER_CRASH, RESTART  # noqa: E402

STATUS_CONTEXT = "nightly/full-run"
UNCOUNTED_CRASH = ("A test process, the app's or the UI test runner's, ended in a crash that xcodebuild counted as no failed test; "
                   "the log has the crash above \"Restarting after unexpected exit\".")


def crashed_uncounted(*logs):
    """Whether xcodebuild started a test process again in any of these logs. It does that by itself after one dies, and when the death
    came before it had heard which test had started, it fails no test and exits 0 once the next try passes (Xcode 27.3: a unit test
    or a UI test that crashes in its class setUp). Every other death it records as a failed test, so with none recorded this is the
    only trace of the crash."""
    for log in logs:
        try:
            with open(log, errors="replace") as f:
                if RESTART in f.read():
                    return True
        except OSError:
            pass
    return False


def summary(path):
    out = subprocess.run(["xcrun", "xcresulttool", "get", "test-results", "summary", "--path", path, "--compact"],
                         capture_output=True, text=True)
    return json.loads(out.stdout) if out.returncode == 0 and out.stdout.strip() else None


def failure_lines(s):
    return [f"{f.get('testName', '?')}: {f.get('failureText', '')}".replace("\t", " ").replace("\n", " ")
            for f in s.get("testFailures", [])]


def record_failures(name, s):
    """Appends one line a failed test to the file PL_NIGHTLY_FAILURES names (failures.tsv of the run, set by nightly_ui_tests.sh):
    stage, test id, message. The id is Xcode's own (Suite/testName()), the one a person types to run that test alone. Stages run side
    by side append at the same time; a line this short goes in whole."""
    path = os.environ.get("PL_NIGHTLY_FAILURES")
    if not path or s is None:
        return
    lines = []
    for f in s.get("testFailures", []):
        test = f.get("testIdentifierString") or f"{f.get('targetName', '?')}/{f.get('testName', '?')}"
        text = f.get("failureText", "").replace("\t", " ").replace("\n", " ")[:300]
        lines.append(f"{name}\t{test}\t{text}\n")
    if lines:
        with open(path, "a") as out:
            out.write("".join(lines))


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
    record_failures(name, s)
    # expected: 0 any number passed, -1 all that ran must run (none skipped), N exactly N passed and none skipped
    crashed = crashed_uncounted(log)
    ok = status == 0 and not crashed and failed == 0 and passed > 0 and (expected == 0 or skipped == 0 and (expected == -1 or passed == expected))
    detail = " | ".join(failures[:8])
    if len(failures) > 8:
        detail += f" | and {len(failures) - 8} more"
    if not detail and crashed:
        detail = f"{UNCOUNTED_CRASH} See {os.path.basename(log)}."
    elif not ok and not detail:
        detail = f"xcodebuild exit {status}, {passed} passed of {expected or 'any'} expected"
    return [name, "passed" if ok else "failed", passed, failed, skipped, detail]


def script_row(name, log, status, path=None):
    """A script that runs the tests itself (the Thread Sanitizer runs): read its log. A race report fails the stage even at exit 0.

    When the script ran xcodebuild with a result bundle (the app's run), the counts and the failed tests come from the bundle. The log's
    "Executed N tests" line covers only the last test process: a test whose process a race report ended starts a new one ("Restarting
    after unexpected exit, crash, or test timeout"), and the tests of every earlier process, the ended one included, are not in it.
    On 20 November 2026 the log read 1098 passed and 0 failed where the bundle read 1103 passed and 2 failed, both crashed.

    A run tsan_unit_tests.sh repeated because the sanitizer itself crashed ends with sanitizer_crash.py's line, so the result is read from
    what follows the last one, as the bundle is the last run's. The detail says so on a pass too."""
    import re
    *crashed, text = (open(log, errors="replace").read() if log else "").split(SANITIZER_CRASH)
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
        record_failures(name, s)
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
    if crashed:
        detail = f"Runs repeated: {len(crashed)}. {SANITIZER_CRASH}" + (f" | {detail}" if detail else "")
    return [name, "passed" if ok else "failed", passed, failed, skipped, detail]


def archive_row(name, log, status):
    """The release archive stage (check_archive.py build): it counts one check, which fails when the build or any check of the archive did.
    Its log's `problem:` lines are the detail, or the Mac smoke check's `not run:` line; a stopped stage or a bare non-zero exit says so instead."""
    text = open(log, errors="replace").read() if log else ""
    problems = [l.strip()[len("problem: "):] for l in text.splitlines() if l.startswith("problem: ")]
    ok = int(status) == 0 and not problems
    detail = ""
    if not ok:
        not_run = [l.strip()[len("Mac smoke check "):] for l in text.splitlines() if l.startswith("Mac smoke check not run: ")]
        bad = problems or not_run or [l.strip() for l in text.splitlines() if "error:" in l][:4]
        if "stopped after" in text:
            bad.insert(0, "the stage hit its time limit and was stopped")
        detail = (" | ".join(bad) or f"exit {status}")[:500]
    return [name, "passed" if ok else "failed", int(ok), int(not ok), 0, detail]


def read_rows(path):
    return [line.rstrip("\n").split("\t") for line in open(path) if line.strip()]


def overall(rows):
    return "passed" if rows and all(r[1] == "passed" for r in rows) else "failed"


def verdict(rows, bad):
    """No row means no stage finished (a run stopped by a signal, or one that ran nothing): that is a failure, never a pass."""
    if not rows:
        return "No stage finished: the run stopped before it recorded any result; see run.log."
    return "All stages passed." if not bad else f"{len(bad)} of {len(rows)} stages failed."


def complete_failures(rows, path):
    """A failed stage that wrote no test line (the build, a start that failed, a time limit, a race report, a speed check, a stopped
    run) gets one line with `-` for the test, so every failure has a line and a fix task can be filed for it."""
    named = set()
    if os.path.exists(path):
        named = {line.split("\t")[0] for line in open(path) if line.strip()}
    with open(path, "a") as out:
        for r in rows:
            if r[1] != "passed" and r[0] not in named:
                out.write(f"{r[0]}\t-\t{r[5].replace(chr(9), ' ')[:300]}\n")


def read_failures(path):
    if not path or not os.path.exists(path):
        return []
    return [line.rstrip("\n").split("\t") for line in open(path) if line.strip()]


def status_fields(rows):
    """The commit status for a run: state (success or failure) and a description, at most 140 characters as GitHub allows."""
    bad = [r for r in rows if r[1] != "passed"]
    rerun = os.environ.get("PL_NIGHTLY_RERUN")
    if overall(rows) == "passed":
        return "success", (f"Passed by {rerun}" if rerun else f"All {len(rows)} stages passed")[:140]
    return "failure", (f"{len(bad)} of {len(rows)} stages failed" if rows else "No stage finished")[:140]


def send_status(slug, commit, state, description, url):
    """Puts the commit status nightly/full-run on the commit through gh-axi; (True, "") or (False, why in gh-axi's words)."""
    out = subprocess.run(["gh-axi", "api", "POST", f"/repos/{slug}/statuses/{commit}", "--raw-field", f"state={state}",
                          "--raw-field", f"context={STATUS_CONTEXT}", "--raw-field", f"description={description}",
                          "--raw-field", f"target_url={url}"], capture_output=True, text=True)
    return out.returncode == 0, " ".join((out.stdout + out.stderr).split())


def post_status(rows, slug, commit, url):
    return send_status(slug, commit, *status_fields(rows), url)


def github_slug(url):
    """owner/repo of a GitHub remote address, ssh or https, with or without the .git ending ("" for any other address)."""
    import re
    m = re.match(r"^(?:git@github\.com:|(?:ssh|https?|git)://(?:[^@/]+@)?github\.com/)([^/]+)/([^/]+?)(?:\.git)?/?$", url.strip())
    return f"{m.group(1)}/{m.group(2)}" if m else ""


def inbox_note(failures, commit, issue, run):
    """The words of the note put in Infinitary's inbox when a run fails: the first mate's automation reads the failing ids from it, a stage
    name standing for a failed stage that named no test, at most 30 of them (the comment on the issue lists all)."""
    listed = read_failures(failures)
    ids = [t[0] if t[1] == "-" else t[1] for t in listed]
    shown = "; ".join(ids[:30]) + (f"; and {len(ids) - 30} more" if len(ids) > 30 else "")
    return (f"Nightly full run failed at {commit} ({len(ids)} failures): {shown}. "
            f"The comment on issue {issue} lists them with the commit range; run folder {run}.")


def report(rows, commit, stamp, run, failures=None, range_text="", mac=""):
    bad = [r for r in rows if r[1] != "passed"]
    lines = [f"Nightly {overall(rows)}: {commit}, {stamp}",
             "", verdict(rows, bad), "",
             *([f"This is {os.environ['PL_NIGHTLY_RERUN']}: the failed commit's app code with the fix's test files and approved pictures.", ""]
               if os.environ.get("PL_NIGHTLY_RERUN") else []),
             "| Stage | Result | Passed | Failed | Skipped |", "| --- | --- | --- | --- | --- |"]
    lines += [f"| {r[0]} | {r[1]} | {r[2]} | {r[3]} | {r[4]} |" for r in rows]
    for r in rows:
        # A passing speed stage still shows its numbers, and a passing Thread Sanitizer stage that it ran again.
        if r[1] != "passed" or r[0].startswith("Speed:") or SANITIZER_CRASH in r[5]:
            lines += ["", f"**{r[0]}**: {r[5]}"]
    listed = read_failures(failures)
    if listed:
        lines += ["", "**Failing tests** (a stage, then the test's id):", ""]
        lines += [f"- `{t[1]}` ({t[0]})" if t[1] != "-" else f"- {t[0]}: no test named" for t in listed]
    if bad and range_text:
        lines += ["", range_text]
    skipped = sum(int(r[4]) for r in rows)
    repeated = [r[0] for r in rows if SANITIZER_CRASH in r[5]]
    retried = f"Only this stage ran its tests again: {repeated[0]}." if repeated else "No test was retried."
    lines += ["", f"Skipped tests are not passes: {skipped} skipped. {retried}", f"Logs and result bundles{f' on {mac}' if mac else ''}: {run}"]
    return "\n".join(lines)


if __name__ == "__main__":
    cmd, args = sys.argv[1], sys.argv[2:]
    if cmd == "row":
        print("\t".join(str(c) for c in row(*args)))
    elif cmd == "script":
        print("\t".join(str(c) for c in script_row(*args)))
    elif cmd == "archive":
        print("\t".join(str(c) for c in archive_row(*args)))
    elif cmd == "report":
        print(report(read_rows(args[0]), *args[1:]))
    elif cmd == "slug":
        print(github_slug(args[0]))
    elif cmd == "inbox-note":
        print(inbox_note(*args))
    elif cmd == "failures":
        complete_failures(read_rows(args[0]), args[1])
    elif cmd == "status":
        ok, why = post_status(read_rows(args[0]), *args[1:])
        if not ok:
            print(why or "gh-axi said nothing")
            sys.exit(1)
    elif cmd == "overall":
        print(overall(read_rows(args[0])))
