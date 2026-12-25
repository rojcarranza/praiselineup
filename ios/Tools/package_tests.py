#!/usr/bin/env python3
"""Runs the local packages' tests on the Mac with `swift test`, no simulator: package_tests.py [--limit S] [--sanitize thread] [--changed | ARG...]

gate_unit_tests.sh hands this script the gate's -only-testing arguments that name a package's test target (<Package>Tests, the
target of ios/Packages/<Package>/Tests), as the test picker writes them for Xcode: -only-testing:DomainTests,
-only-testing:DomainTests/PadTests or -only-testing:DomainTests/PadTests/testName. Each becomes a `swift test --filter` of its package,
and every package named runs once. With no argument every package under ios/Packages that has a Tests folder runs whole.

With --changed, each package holding a file this branch changed runs whole, and no other. The gate runs that beside the picker
(extra_tests in .baseline/profile.json), because the picker runs only the tests that name a changed file, and many of a package's files
are named by no test. The change is read as the picker reads it: against the default branch, uncommitted and new files included.
The picker's run comes first and may already have run a package whole on the same files, so a package that passed whole earlier in the
same `baseline gate` is not run again: Domain's tests take about two minutes.

xcodebuild stops a test that runs over its allowance (-default-test-execution-time-allowance); `swift test` has no such limit, so this
script reads the run's output and stops the run when one test has run --limit seconds without finishing (0: no limit). A unit test that
takes that long hangs, and without a limit the gate would wait on it until the picker's budget ends. XCTest names a test as it starts
and ends ("Test Case '-[DomainTests.PadTests testX]' started."); Swift Testing does too ("◇ Test x() started.", "✔ Test x() passed
after 0.1 seconds."), running several at once, so each test is timed from its own start line.

The packages' tests play on the Mac itself, whose audio output takes in nothing while it is in a dark wake, as in the gate's night runs. So
a silent clip is played first (audio_output_probe.py), and when it does not finish, PL_MAC_OUTPUT_STALLED is set for the tests and the one
test that opens the output skips.

The exit status is 0 only when every package's run passed.
"""

import argparse
import os
import queue
import re
import signal
import subprocess
import sys
import tempfile
import threading
import time

from audio_output_probe import mac_output_takes_sound

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
PACKAGES = os.path.join("ios", "Packages")
ONLY = "-only-testing:"

XCTEST_START = re.compile(r"^Test Case '(.+)' started\.")
XCTEST_END = re.compile(r"^Test Case '(.+)' (?:passed|failed|skipped) \(")
# A parameterized test's cases print only their start ("◇ Test case passing 1 argument ... started.") and end with their test, so
# only a test's own start counts; "Test run" is the whole run.
TESTING_START = re.compile(r"^\S+ Test (?!case passing |run started)(.+) started\.$")
TESTING_END = re.compile(r"^\S+ Test (.+?)(?: with \d+ test cases?)? (?:passed after|failed after|skipped)")


def packages(root):
    """The packages that have tests, by folder name."""
    folder = os.path.join(root, PACKAGES)
    return sorted(name for name in os.listdir(folder)
                  if os.path.isfile(os.path.join(folder, name, "Package.swift")) and os.path.isdir(os.path.join(folder, name, "Tests")))


def package_of(arg, known):
    """The package an -only-testing argument names, or None when it names no package's test target (the app's own targets)."""
    if not arg.startswith(ONLY):
        return None
    target = arg[len(ONLY):].split("/", 1)[0]
    name = target[:-len("Tests")] if target.endswith("Tests") else None
    return name if name in known else None


def changed_files(root):
    """The files this branch changed from the default branch, uncommitted and new ones included; None when git cannot tell."""
    def git(*args):
        done = subprocess.run(["git", *args], cwd=root, capture_output=True, text=True)
        return done.stdout if done.returncode == 0 else None

    base = next((ref for ref in ("origin/HEAD", "origin/main", "main") if git("rev-parse", "--verify", "--quiet", ref + "^{commit}")), None)
    fork = git("merge-base", "HEAD", base) if base else None
    if fork is None:
        return None
    lists = [git("diff", "--name-only", "--no-renames", "-z", fork.strip()), git("ls-files", "--others", "--exclude-standard", "-z")]
    return None if None in lists else [name for text in lists for name in text.split("\0") if name]


def changed_packages(root, known):
    """The packages with a changed file; every package when the change cannot be read."""
    files = changed_files(root)
    if files is None:
        return known
    return [name for name in known if any(path.startswith(f"ios/Packages/{name}/") for path in files)]


def gate_record():
    """The file naming the packages that passed whole in the `baseline gate` above this run, or None outside a gate.

    The gate runs on a committed tree, so its files stay the same from its first command to its last. The file is named for the gate's
    process and its start time, because the Mac gives a finished gate's process id to a later program.
    """
    def shown(field, pid):
        return subprocess.run(["ps", "-o", field + "=", "-p", pid], capture_output=True, text=True).stdout.strip()

    pid = str(os.getppid())
    while pid.isdigit() and int(pid) > 1:
        # As gate_unit_tests.sh finds `baseline tests`: a path may hold a space, and a shell's -c text may only name the gate.
        before, named, _ = (" " + shown("command", pid)).replace("/baseline gate", " baseline gate").partition(" baseline gate")
        if named and " -c " not in before + " ":
            started = re.sub(r"\W+", "-", shown("lstart", pid))
            return os.path.join(tempfile.gettempdir(), "PL-package-tests", f"{pid}-{started}")
        pid = shown("ppid", pid)
    return None


def passed_whole(record):
    """The packages the record names; none outside a gate or before the first."""
    if record is None or not os.path.isfile(record):
        return []
    with open(record) as f:
        return f.read().split()


def test_filter(arg):
    """The `swift test --filter` pattern for an -only-testing argument: SwiftPM matches it against Target.Class/test."""
    parts = arg[len(ONLY):].split("/")
    pattern = "^" + re.escape(parts[0]) + r"\."
    if len(parts) > 1:
        pattern += re.escape(parts[1]) + ("(/|$)" if len(parts) == 2 else "/" + re.escape(parts[2]) + r"(\(\))?$")
    return pattern


def plan(args, known):
    """[(package, [filter, ...])] in name order; an empty filter list runs the whole package."""
    if not args:
        return [(name, []) for name in known]
    chosen = {}
    for arg in args:
        name = package_of(arg, known)
        if name is None:
            raise SystemExit(f"package_tests.py: {arg} names no package's test target (known: {', '.join(known)})")
        chosen.setdefault(name, []).append(test_filter(arg))
    return [(name, filters) for name, filters in sorted(chosen.items())]


def watch(command, limit, extra, out=sys.stdout):
    """Runs the command, with the `extra` environment, and passes its output on; stops it when a test runs over `limit` seconds.
    Returns (status, the test stopped)."""
    # Into a pipe, XCTest and Swift Testing hold their output until the run ends, so a test that hangs would never be seen to start.
    live = dict(os.environ, NSUnbufferedIO="YES", **extra)
    process = subprocess.Popen(command, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, errors="replace",
                               start_new_session=True, env=live)
    lines = queue.Queue()

    def read():
        for line in process.stdout:
            lines.put(line)
        lines.put(None)

    threading.Thread(target=read, daemon=True).start()
    running = {}
    while True:
        try:
            line = lines.get(timeout=1)
        except queue.Empty:
            line = ""
        if line is None:
            break
        if line:
            out.write(line)
            out.flush()
            text = line.rstrip("\n")
            started = XCTEST_START.match(text) or TESTING_START.match(text)
            ended = XCTEST_END.match(text) or TESTING_END.match(text)
            if ended:
                running.pop(ended.group(1), None)
            elif started:
                running[started.group(1)] = time.monotonic()
        over = [name for name, since in running.items() if limit and time.monotonic() - since > limit]
        if over:
            os.killpg(process.pid, signal.SIGKILL)
            process.wait()
            return 1, over[0]
    return process.wait(), None


def main(argv=None, root=ROOT):
    parser = argparse.ArgumentParser(description=__doc__.split("\n", 1)[0],
                                     usage="%(prog)s [--limit S] [--sanitize thread] [--changed | -only-testing:<Package>Tests[/Class[/test]] ...]")
    parser.add_argument("--limit", type=float, default=60, help="seconds one test may run; 0 sets no limit")
    parser.add_argument("--sanitize", choices=["thread"], help="build and test under the Thread Sanitizer")
    parser.add_argument("--changed", action="store_true", help="run each package this branch changed, whole")
    # The -only-testing arguments start with a dash, so argparse reads them as options it does not know; they are taken from there.
    args, only = parser.parse_known_args(argv)
    unknown = [arg for arg in only if not arg.startswith(ONLY)]
    if unknown:
        parser.error(f"unrecognized arguments: {' '.join(unknown)}")
    if args.changed and only:
        parser.error("--changed takes no -only-testing argument")
    known = packages(root)
    record = gate_record()
    if args.changed:
        known = changed_packages(root, known)
        print(f"package_tests.py: changed packages: {', '.join(known) or 'none'}", flush=True)
        done = [name for name in known if name in passed_whole(record)]
        if done:
            print(f"package_tests.py: already passed whole in this gate: {', '.join(done)}", flush=True)
        known = [name for name in known if name not in done]
    failed = []
    runs = plan(only, known)
    extra = {}
    if runs and not mac_output_takes_sound():
        extra["PL_MAC_OUTPUT_STALLED"] = "1"
        print("package_tests.py: the Mac's audio output takes nothing in (dark wake?): the live count-in test will skip", flush=True)
    for name, filters in runs:
        command = ["swift", "test", "--package-path", os.path.join(root, PACKAGES, name)]
        command += [word for pattern in filters for word in ("--filter", pattern)]
        command += ["--sanitize", args.sanitize] if args.sanitize else []
        print(f"package_tests.py: {name}: {' '.join(command[1:])}", flush=True)
        status, stopped = watch(command, args.limit, extra)
        if stopped:
            print(f"error: {stopped} ran longer than {args.limit:g} seconds, so the {name} run was stopped", flush=True)
        if status != 0:
            failed.append(name)
        elif record and not filters and not args.sanitize:
            os.makedirs(os.path.dirname(record), exist_ok=True)
            with open(record, "a") as f:
                f.write(name + "\n")
    if failed:
        print(f"package_tests.py: failed: {', '.join(failed)}", flush=True)
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
