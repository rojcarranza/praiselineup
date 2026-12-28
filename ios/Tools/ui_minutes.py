#!/usr/bin/env python3
"""The limit on one change's UI and speed tests: LIMIT_MINUTES in all, and what goes over it waits for the full run (issue #1298).

  ui_minutes.py report                                 the last line of a change's report: minutes planned and spent, and the tests left
  ui_minutes.py save <iphone|ipad> <log>... [--total]  save each passed test's seconds from xcodebuild logs into ui_test_times.tsv; with
                                                       --total, also the logs' sum as the full run's
  ui_minutes.py grown <run folder>                     a line for the full run's summary when a device's UI tests took over 10 percent
                                                       longer than the saved full run; nothing otherwise
  ui_minutes.py check --device <type> -- <program>     refuse with exit 3 when the program is an xcodebuild whose UI tests go over
  ui_minutes.py run --device <type> -- xcodebuild ...  the same, then run it, count it and stop a hung test

task_simulator.sh run calls check before it waits for anything, and puts limited/xcodebuild, which calls run, first in its program's
PATH. So a test run started by a script counts too, whose tests no one can read off the script's name.

The minutes a run plans are the saved seconds of the tests it names on its device, times -test-iterations, plus BUILD_SECONDS when it
builds. The change's tally holds each run: once a run has ended it counts what it took, its build included, and until then at least
what it planned. The tally is ui-test-minutes.json in the working copy's own git folder
(`git rev-parse --git-path ui-test-minutes.json`), which no commit and no cleaning of build folders reaches. A working copy that
starts a second change deletes it.
"""

import contextlib
import fcntl
import glob
import json
import math
import os
import re
import shutil
import signal
import statistics
import subprocess
import sys
import time
import uuid

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import slow_tests  # noqa: E402
from nightly_rerun import Tests, declarations, normalized, suite  # noqa: E402

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
TARGET = "PraiseLineupUITests"
FOLDER = f"ios/{TARGET}/"
TIMES = "ios/Tools/ui_test_times.tsv"
FULL_RUN = "full run"  # the row of the times file that holds the UI stages' whole time

LIMIT_MINUTES = 150
# A test over this on a device needs a reason in the times file (check_ui_times.py). A test with no saved time counts as this long.
SLOW_SECONDS = 60
# A cold build of the app and its tests takes 72 to 106 s (docs/IOS-RUNS.md), and the tests start some seconds after it.
BUILD_SECONDS = 120
# No UI test may take longer: xcodebuild stops it, fails it and goes on with the next one.
HUNG_SECONDS = 600
REFUSED = 3
STOPS = (signal.SIGHUP, signal.SIGINT, signal.SIGTERM)
GROWN_PERCENT = 10

DEVICES = ("iphone", "ipad")
SHOWN = {"iphone": "iPhone", "ipad": "iPad"}
ACTIONS = {"build", "test", "build-for-testing", "test-without-building"}
# xcodebuild's line for a finished test on one simulator. With several at once (PL_NIGHTLY_UI_WORKERS) it writes another, not read here.
FINISHED = re.compile(rf"^Test Case '-\[{TARGET}\.(\w+) (\w+)\]' (\w+) \(([\d.]+) seconds\)", re.M)


# --- The saved times ---

def read_times(path):
    """{test: ({device: seconds, or None where the test does not run}, reason, line number)}; FULL_RUN is one of the names."""
    times = {}
    with open(path, encoding="utf-8") as f:
        for number, line in enumerate(f, 1):
            if line.startswith("#") or not line.strip():
                continue
            name, iphone, ipad, reason = (line.rstrip("\n").split("\t") + [""])[:4]
            times[name] = ({d: None if s == "-" else int(s) for d, s in zip(DEVICES, (iphone, ipad))}, reason.strip(), number)
    return times


def write_times(path, times):
    with open(path, encoding="utf-8") as f:
        head = [line for line in f if line.startswith("#")]
    rows = []
    for name in sorted(times, key=lambda n: (n != FULL_RUN, n)):
        seconds, reason = times[name][:2]
        rows.append("\t".join([name, *("-" if seconds[d] is None else str(seconds[d]) for d in DEVICES), reason]).rstrip("\t") + "\n")
    with open(path, "w", encoding="utf-8") as f:
        f.writelines(head + rows)


def finished(text):
    """(test, result, seconds) of each test an xcodebuild log says finished."""
    for owner, name, result, seconds in FINISHED.findall(text):
        yield f"{owner}/{name}", result, float(seconds)


def seconds_of(times, test, device):
    """None is a test with no saved time at all, 0 one that skips on this device."""
    if test not in times:
        return None
    return times[test][0][device] or 0


# --- What a run is asked to test ---

def ui_files(root):
    files = {}
    for folder, _, names in os.walk(os.path.join(root, FOLDER)):
        for name in names:
            if name.endswith(".swift"):
                path = os.path.join(folder, name)
                with open(path, encoding="utf-8") as f:
                    files[os.path.relpath(path, root)] = f.read()
    return files


def names_of(tests):
    """Every UI test of the tree as Suite/test, in the order of the files."""
    return [f"{suite(d)}/{d.name}" for path in sorted(tests.tests) for d in tests.tests[path]]


def option(words, name):
    """The values of an xcodebuild option written -name:value or -name value."""
    values = [w[len(name) + 1:] for w in words if w.startswith(name + ":")]
    return values + [words[i + 1] for i, w in enumerate(words[:-1]) if w == name]


def identifiers(values):
    """The UI tests' identifiers among them, without the target: "" is all of it."""
    found = []
    for value in values:
        target, _, rest = value.partition("/")
        if target == TARGET:
            found.append(rest[:-2] if rest.endswith("()") else rest)
    return found


def within(test, identifier):
    return not identifier or test == identifier or test.startswith(identifier + "/")


def asked(program, all_tests):
    """(the UI tests an xcodebuild command runs, in the order it names them, repeats, whether it builds), or None when it runs none.
    all_tests is called only when it may, as reading the tree takes over a second."""
    actions = ACTIONS.intersection(program)
    if not program or os.path.basename(program[0]) != "xcodebuild" or not actions.intersection(("test", "test-without-building")):
        return None
    named, skip = option(program, "-only-testing"), identifiers(option(program, "-skip-testing"))
    only = identifiers(named) if named else [""]  # with none named, the whole scheme, its UI tests included
    if not only:
        return None
    everything, chosen = all_tests(), []
    for identifier in only:
        chosen += [t for t in everything if within(t, identifier) and t not in chosen and not any(within(t, s) for s in skip)]
    return (chosen, int((option(program, "-test-iterations") or ["1"])[0]), "test" in actions) if chosen else None


def edited_tests(root, tests):
    """The UI tests this branch adds or changes against origin/main; none when git cannot say."""
    try:
        base = subprocess.run(["git", "-C", root, "merge-base", "origin/main", "HEAD"], check=True, capture_output=True, text=True).stdout.strip()
        changed = [path for path in slow_tests.changed_files(root) if tests.tests.get(path)]
    except (OSError, subprocess.CalledProcessError):
        return set()
    edited = set()
    for path in changed:
        old = subprocess.run(["git", "-C", root, "show", f"{base}:{path}"], capture_output=True, text=True)
        before = old.stdout if old.returncode == 0 else ""
        code = {f"{suite(d)}/{d.name}": normalized(before[d.start:d.end]) for d in declarations(before) if d.kind == "func"}
        for d in tests.tests[path]:
            name = f"{suite(d)}/{d.name}"
            if code.get(name) != normalized(tests.files[path][d.start:d.end]):
                edited.add(name)
    return edited


# --- The change's tally ---

def born(pid):
    """When this process started, or "" when there is none: a process id alone may since be another program's."""
    return subprocess.run(["ps", "-o", "lstart=", "-p", str(pid)], capture_output=True, text=True).stdout.strip()


def used(run, now, alive):
    """The seconds of the limit a run takes."""
    if run["spent"] is not None:
        return run["spent"]
    # Killed before it could say how long it took, its plan is the best figure there is.
    return max(run["planned"], now - run["since"]) if alive else run["planned"]


class Tally:
    """The runs of this working copy's change. Every read and write between is one step for the runs that start at the same time."""

    def __init__(self, path, copy, clock=time.time, born=born):
        self.path, self.copy, self.clock, self.born = path, copy, clock, born

    @contextlib.contextmanager
    def held(self):
        with open(self.path + ".lock", "w") as lock:
            fcntl.flock(lock, fcntl.LOCK_EX)
            data = {}
            if os.path.exists(self.path):
                with open(self.path, encoding="utf-8") as f:
                    data = json.load(f)
            # Infinitary moves a finished task's working copy to the next task, and its git folder keeps the last change's tally.
            if data.get("copy") != self.copy:
                data = {"copy": self.copy, "runs": [], "left": {d: [] for d in DEVICES}}
            yield data
            with open(self.path + ".new", "w", encoding="utf-8") as f:
                json.dump(data, f, indent=1)
            os.replace(self.path + ".new", self.path)

    def total(self, data):
        return sum(used(run, self.clock(), self.born(run["pid"]) == run["born"] != "") for run in data["runs"])

    def ask(self, device, tests, planned, pid=None):
        """(the run's id, or None when it goes over the limit, the seconds used before it). Without a pid it only asks: no run starts."""
        with self.held() as data:
            before = self.total(data)
            left = data["left"][device]
            if before + planned > LIMIT_MINUTES * 60:
                left += [t for t in tests if t not in left]
                return None, before
            run_id = uuid.uuid4().hex[:8]
            if pid is not None:
                data["left"][device] = [t for t in left if t not in tests]
                data["runs"].append({"id": run_id, "device": device, "tests": len(tests), "planned": planned, "since": self.clock(),
                                     "spent": None, "pid": pid, "born": self.born(pid)})
            return run_id, before

    def end(self, run_id):
        with self.held() as data:
            for run in data["runs"]:
                if run["id"] == run_id:
                    run["spent"] = self.clock() - run["since"]


def tally(root):
    path = subprocess.run(["git", "-C", root, "rev-parse", "--path-format=absolute", "--git-path", "ui-test-minutes.json"],
                          check=True, capture_output=True, text=True).stdout.strip()
    return Tally(path, os.path.realpath(root))


# --- The commands ---

def say(text):
    print(f"UI test minutes: {text}", file=sys.stderr)


def minutes(seconds):
    return math.ceil(seconds / 60)


def by_suite(chosen, times, device, everything):
    """The tests as -only-testing takes them: a suite's name where all of its tests that run on the device are among them."""
    shown, suites = [], {}
    for test in everything:
        if seconds_of(times, test, device) != 0:
            suites.setdefault(test.partition("/")[0], []).append(test)
    for test in chosen:
        owner = test.partition("/")[0]
        name = owner if len(suites[owner]) > 1 and set(suites[owner]) <= set(chosen) else test
        if name not in shown:
            shown.append(name)
    return shown


def counted(tests):
    return "1 test" if len(tests) == 1 else f"{len(tests)} tests"


def that_fit(order, cost, room):
    """The tests, first in order first, that fit into this many seconds: each one that still does."""
    fit = []
    for test in order:
        if cost[test] <= room:
            room -= cost[test]
            fit.append(test)
    return fit


def ask(root, device, program, pid=None):
    """0 for a program with no UI tests, else the id of the run it may make, or None when it is refused."""
    tree = []

    def all_tests():
        tree.append(Tests(ui_files(root)))
        return names_of(tree[0])

    run = asked(program, all_tests)
    if run is None:
        return 0
    tests, repeats, builds = run
    times = read_times(os.path.join(root, TIMES))
    tests = [t for t in tests if seconds_of(times, t, device) != 0]
    unsaved = [t for t in tests if t not in times]
    cost = {t: repeats * (SLOW_SECONDS if t in unsaved else seconds_of(times, t, device)) for t in tests}
    build = BUILD_SECONDS * builds
    planned = sum(cost.values()) + build
    run_id, before = tally(root).ask(device, tests, planned, pid)
    what = f"{counted(tests)} on the {SHOWN[device]}, {minutes(planned)} min{' with its build' if builds else ''}"
    if run_id is None or pid is not None:
        if unsaved:
            say(f"no saved time, so counted as {SLOW_SECONDS} s each: {', '.join(unsaved)}")
        say(f"{'refused. ' if run_id is None else ''}This run plans {what}; this change has used {minutes(before)} of its {LIMIT_MINUTES}.")
    if run_id is None:
        edited = edited_tests(root, tree[0])
        order = sorted(tests, key=lambda t: t not in edited)  # sorted keeps the command's own order among equals
        fit = by_suite(that_fit(order, cost, LIMIT_MINUTES * 60 - before - build), times, device, names_of(tree[0]))
        say("these still fit, the tests this change edits first and then in the order you named them:" if fit else "none of its tests fits any more.")
        for name in fit:
            print(f"  -only-testing:{TARGET}/{name}", file=sys.stderr)
        say("the rest waits for the full run; `python3 ios/Tools/ui_minutes.py report` lists it for the change's report.")
    return run_id


def let_stops_in(mask):
    """Right before a program takes this process's place. A stop held back until now ends it here: Python's own handler of Control-C,
    still in place, would note the stop and lose it when the program starts."""
    if signal.getsignal(signal.SIGINT) != signal.SIG_IGN:
        signal.signal(signal.SIGINT, signal.SIG_DFL)
    signal.pthread_sigmask(signal.SIG_SETMASK, mask)


def run(root, device, program):
    """The program's own exit status, or REFUSED."""
    folder = os.path.join(os.path.dirname(os.path.abspath(__file__)), "limited")
    path = os.pathsep.join(p for p in os.environ.get("PATH", os.defpath).split(os.pathsep) if os.path.realpath(p) != os.path.realpath(folder))
    real = shutil.which(program[0], path=path)
    if real is None:
        say(f"no {program[0]} in PATH")
        return 127
    # Held back from before the run is counted until this process can pass a stop on: one in between would end this process alone, and
    # leave xcodebuild going and the run counted with its plan.
    mask = signal.pthread_sigmask(signal.SIG_BLOCK, STOPS)
    run_id = ask(root, device, program, os.getpid())
    if run_id is None:
        return REFUSED
    if run_id == 0:
        let_stops_in(mask)
        os.execv(real, [real, *program[1:]])
    limits = [] if "-test-timeouts-enabled" in program else [
        "-test-timeouts-enabled", "YES", "-default-test-execution-time-allowance", str(HUNG_SECONDS)]
    try:
        child = subprocess.Popen([real, *limits, *program[1:]], preexec_fn=lambda: let_stops_in(mask))
        for number in (signal.SIGHUP, signal.SIGTERM):
            signal.signal(number, lambda n, _: child.send_signal(n))
        # Control-C reaches xcodebuild by itself, and a second one would have it leave without ending its tests. Only one held back is
        # passed on: it may have come before there was an xcodebuild, and no test runs yet.
        if signal.SIGINT in signal.sigpending():
            child.send_signal(signal.SIGINT)
        if signal.getsignal(signal.SIGINT) != signal.SIG_IGN:
            signal.signal(signal.SIGINT, lambda *_: None)
        signal.pthread_sigmask(signal.SIG_SETMASK, mask)
        status = child.wait()
    finally:
        # Held back again, from the git that finds the tally too: a second Control-C would end it, and the run would count with its plan.
        signal.pthread_sigmask(signal.SIG_BLOCK, STOPS)
        tally(root).end(run_id)
    return 128 - status if status < 0 else status


def report(root):
    change = tally(root)
    with change.held() as data:
        planned, spent, left = sum(r["planned"] for r in data["runs"]), change.total(data), data["left"]
    times, everything = read_times(os.path.join(root, TIMES)), names_of(Tests(ui_files(root)))
    parts = []
    for device in DEVICES:
        waiting = [t for t in left[device] if t in everything]
        if waiting:
            parts.append(f"{counted(waiting)} on the {SHOWN[device]} ({', '.join(by_suite(waiting, times, device, everything))})")
    print(f"UI test minutes: planned {minutes(planned)}, spent {minutes(spent)} of {LIMIT_MINUTES}. "
          f"Left to the full run: {'; '.join(parts) or 'none'}.")
    return 0


def save(root, device, logs, total):
    path = os.path.join(root, TIMES)
    times, taken, whole = read_times(path), {}, 0
    for log in logs:
        with open(log, encoding="utf-8", errors="replace") as f:
            for test, result, seconds in finished(f.read()):
                whole += seconds
                if result == "passed":
                    taken.setdefault(test, []).append(seconds)
    if not taken:
        print(f"no passed UI test in {', '.join(logs)}", file=sys.stderr)
        return 1
    new = {test: math.ceil(statistics.median(all_of_it)) for test, all_of_it in taken.items()}
    if total:
        new[FULL_RUN] = math.ceil(whole)
    for name, seconds in sorted(new.items()):
        both, reason = times.get(name, ({d: None for d in DEVICES}, ""))[:2]
        print(f"{name}: {both[device] if both[device] is not None else '-'} to {seconds} s on the {SHOWN[device]}")
        times[name] = ({**both, device: seconds}, reason)
    write_times(path, times)
    return 0


def grown(root, folder):
    """Whole totals, so tests added since count as well as slower ones. A run of part of the tests is only ever shorter."""
    saved = read_times(os.path.join(root, TIMES))[FULL_RUN][0]
    for device in DEVICES:
        taken = 0
        for log in glob.glob(os.path.join(glob.escape(folder), f"ui-{device}*.log")):
            with open(log, encoding="utf-8", errors="replace") as f:
                taken += sum(seconds for _, _, seconds in finished(f.read()))
        if taken * 100 > saved[device] * (100 + GROWN_PERCENT):
            percent = math.floor((taken / saved[device] - 1) * 100)
            print(f"\nUI tests on the {SHOWN[device]} took {minutes(taken)} min, {percent} percent more than the saved {minutes(saved[device])} min "
                  f"({TIMES}). Find what grew; when it is meant, save the new times: ui_minutes.py save {device} <log>... --total.")
    return 0


def main(argv, root=ROOT):
    command, args = argv[0] if argv else "", argv[1:]
    if command in ("check", "run") and args[:1] == ["--device"] and args[2:3] == ["--"] and args[3:]:
        device, program = "ipad" if args[1].lower().startswith("ipad") else "iphone", args[3:]
        if command == "run":
            return run(root, device, program)
        return REFUSED if ask(root, device, program) is None else 0
    if command == "report" and not args:
        return report(root)
    if command == "grown" and len(args) == 1:
        return grown(root, args[0])
    if command == "save" and args and args[0] in DEVICES:
        logs = [a for a in args[1:] if a != "--total"]
        if logs:
            return save(root, args[0], logs, "--total" in args)
    print(__doc__, file=sys.stderr)
    return 2


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
