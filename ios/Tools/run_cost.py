#!/usr/bin/env python3
"""Measures the processor time and memory an iOS build or test takes: build tools and each simulator's process tree.

    run_cost.py [--match <path>] [--out <samples.jsonl>] -- <program> [arguments]   measure while the program runs
    run_cost.py [--match <path>] [--out <samples.jsonl>]                            measure until Ctrl-C or SIGTERM

Ctrl-C, SIGTERM and SIGHUP are passed on to the program; one that comes before it has started ends the measurement without it.

It reads every 2 seconds, ps for processor time and top for memory, and prints one line per group when it ends:

    sim:<udid>   everything under that simulator's launchd_sim
    simless:<slot>  the app and its tests run with no simulator (no_simulator_tests.sh), all hosts of one working copy
    simhost      CoreSimulator's helpers on the Mac, shared by every simulator
    build        compilers, linkers, Xcode's build service and test hosts on the Mac, with what they start
    otherbuild   with --match, build tools whose command line does not name that path and that no build above started

It reads every process on the Mac, not only the program's own tree, because Xcode's build service and simulators run
outside it. So other work that runs at the same time is counted too: measure on a quiet Mac, or read only the groups
that are yours. A process that ends between two readings loses its last seconds. Memory is each process's footprint, top's
MEM, added up: resident size counts pages that processes share once for each, which puts a waiting simulator's some
200 processes above 20 GB when they hold under 2. Each reading of top costs up to a processor-second, in no printed
group. --out keeps every reading, one JSON object per line.
"""
import argparse
import json
import os
import re
import signal
import subprocess
import sys
import time

INTERVAL = 2.0
STOPS = (signal.SIGHUP, signal.SIGINT, signal.SIGTERM)
BUILD = {
    "AssetCatalogSimulatorAgent", "SWBBuildService", "XCBBuildService", "actool", "clang", "codesign", "dsymutil",
    "ibtool", "ld", "libtool", "stoke", "swift-build", "swift-driver", "swift-frontend", "swift-package",
    "swift-plugin-server", "swift-test", "swiftc", "swiftpm-testing-helper", "xcodebuild", "xctest",
}
SIM_HOST = {
    "CoreSimulatorBridge", "SimLaunchHost", "SimMetalHost", "SimRenderServer", "SimStreamProcessorService",
    "SimulatorTrampoline", "Simulator", "com.apple.CoreSimulator.CoreSimulatorService", "simdiskimaged",
}


def cpu_seconds(text):
    """ps's cumulative processor time, [[dd-]hh:]mm:ss.cc, in seconds."""
    days, _, clock = text.rpartition("-")
    seconds = 0.0
    for part in clock.split(":"):
        seconds = seconds * 60 + float(part)
    return int(days or 0) * 86400 + seconds


def parse_memory(table):
    """Each process id's memory footprint in MiB, from `top -l 1 -stats pid,mem`."""
    units = {"B": 1 / 1048576, "K": 1 / 1024, "M": 1, "G": 1024}
    found = re.findall(r"^(\d+)[*-]? +(\d+(?:\.\d+)?)([BKMG])[+-]? *$", table, re.MULTILINE)
    return {int(pid): float(size) * units[unit] for pid, size, unit in found}


def parse(table, names):
    """Processes by id, from `ps -o pid=,ppid=,time=,args=` and `ps -o pid=,comm=`. The program's name comes from
    the second, since a path in args can hold spaces, as a simulator runtime's does."""
    name_of = {}
    for line in names.splitlines():
        fields = line.split(None, 1)
        if len(fields) == 2:
            name_of[int(fields[0])] = fields[1].strip().rsplit("/", 1)[-1]
    processes = {}
    for line in table.splitlines():
        fields = line.split(None, 3)
        if len(fields) < 4:
            continue
        pid = int(fields[0])
        args = fields[3]
        name = name_of.get(pid) or args.split(" ")[0].rsplit("/", 1)[-1]
        processes[pid] = (int(fields[1]), cpu_seconds(fields[2]), name, args)
    return processes


def classify(processes, match=""):
    """Each process id's group. A process under a simulator's launchd_sim belongs to that simulator whatever it is."""
    groups = {}

    def group(pid, depth=0):
        if pid in groups:
            return groups[pid]
        if pid not in processes or depth > 40:
            return "other"
        parent, _, name, args = processes[pid]
        device = re.search(r"Devices/([0-9A-F-]{36})", args) if name == "launchd_sim" else None
        above = None if device else group(parent, depth + 1)
        # A working copy's hosts are <bundle id>.simless<n> for looks and <bundle id>.simless<n>-test<m> for tests.
        host = re.search(r"/Library/Caches/simless/slots/[^/]*\.(simless\d+)(?:-\w+)?/", args)
        if device:
            found = "sim:" + device.group(1)
        elif above.startswith("sim:"):
            found = above
        elif host and name not in BUILD:
            found = "simless:" + host.group(1)
        elif name in SIM_HOST:
            found = "simhost"
        elif name in BUILD and match in args:
            found = "build"
        elif above in ("build", "otherbuild"):
            found = above
        elif name in BUILD:
            found = "otherbuild"
        else:
            found = "other"
        groups[pid] = found
        return found

    for pid in processes:
        group(pid)
    return groups


class Totals:
    """Adds up readings. The first one only sets each process's starting point, so work done before it is not counted."""

    def __init__(self, match="", cores=None):
        self.match = match
        self.cores = cores or os.cpu_count()
        self.seen = None
        self.at = None
        self.first = None
        self.groups = {}

    def add(self, when, processes, memory):
        """Returns this reading's {group: [processor-seconds since the last one, footprint MiB, processes]}."""
        reading = {}
        for pid, group in classify(processes, self.match).items():
            _, used, name, _ = processes[pid]
            entry = reading.setdefault(group, [0.0, 0.0, 0])
            entry[1] += memory.get(pid, 0)
            entry[2] += 1
            if self.seen is None:
                continue
            before = self.seen.get(pid)
            if before and before[1] == name:
                entry[0] += max(0.0, used - before[0])
            elif used <= (when - self.at) * self.cores:
                # A process started since the last reading cannot have used more than that. One that did is an old
                # process the last reading missed, and its whole time would be counted as this interval's.
                entry[0] += used
        for group, (used, mib, _) in reading.items():
            total = self.groups.setdefault(group, {"seconds": 0.0, "mib": 0.0, "cores": 0.0})
            total["seconds"] += used
            total["mib"] = max(total["mib"], mib)
            if self.at is not None and when > self.at:
                total["cores"] = max(total["cores"], used / (when - self.at))
        self.seen = {pid: (values[1], values[2]) for pid, values in processes.items()}
        self.first = when if self.first is None else self.first
        self.at = when
        return reading

    def report(self):
        lines = [f"measured {self.at - self.first:.0f} s",
                 f"{'group':<42}{'processor-s':>12}{'peak cores':>12}{'peak MiB':>10}"]
        for group, total in sorted(self.groups.items(), key=lambda item: -item[1]["seconds"]):
            if group != "other":
                lines.append(f"{group:<42}{total['seconds']:>12.0f}{total['cores']:>12.1f}{total['mib']:>10.0f}")
        return "\n".join(lines)


def read_processes():
    def output(*command):
        # In a session of its own: Ctrl-C and a closed terminal reach the whole group, and would end this reading with an error.
        return subprocess.run(
            command, capture_output=True, text=True, errors="replace", check=True, start_new_session=True).stdout
    processes = parse(output("ps", "-axww", "-o", "pid=,ppid=,time=,args="), output("ps", "-axww", "-o", "pid=,comm="))
    return processes, parse_memory(output("top", "-l", "1", "-stats", "pid,mem"))


def main(argv):
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--match", default="", help="count as build only tools whose command line names this path")
    parser.add_argument("--out", help="also write every reading to this file")
    parser.add_argument("program", nargs=argparse.REMAINDER, help="after --, the program to measure")
    options = parser.parse_args(argv)
    program = options.program[1:] if options.program[:1] == ["--"] else options.program

    stop = None
    child = None

    def stopped(signum, _frame):
        nonlocal stop
        stop = signum
        if child:
            child.send_signal(signum)

    for signum in STOPS:
        signal.signal(signum, stopped)

    totals = Totals(options.match)
    out = open(options.out, "w") if options.out else None

    def read():
        when = time.time()
        groups = totals.add(when, *read_processes())
        if out:
            out.write(json.dumps({"t": round(when, 2), "groups": {
                key: [round(used, 2), round(mib), count] for key, (used, mib, count) in groups.items()}}) + "\n")
            out.flush()

    read()
    if program:
        # Held back while the program starts, when there is no child yet to pass a stop on to.
        mask = signal.pthread_sigmask(signal.SIG_BLOCK, STOPS)
        if stop:
            print("stopped before the program started", file=sys.stderr)
            return 128 + stop
        child = subprocess.Popen(program, preexec_fn=lambda: signal.pthread_sigmask(signal.SIG_SETMASK, mask))
        signal.pthread_sigmask(signal.SIG_SETMASK, mask)
    while True:
        deadline = time.time() + INTERVAL
        while time.time() < deadline and not (child and child.poll() is not None) and not (stop and not child):
            time.sleep(0.1)
        read()
        if (child and child.poll() is not None) or (not child and stop):
            break
    if out:
        out.close()
    print(totals.report(), file=sys.stderr)
    if not child:
        return 0
    return child.returncode if child.returncode >= 0 else 128 - child.returncode


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
