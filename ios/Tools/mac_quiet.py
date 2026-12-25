"""Waits for this Mac to be free before the full run's speed stage measures (PLS-1003).

  mac_quiet.py --wait <s> [--poll <s>] [--own <name>]   prints what it found; exits 0 once the Mac is quiet, 1 when it was still
                                                        busy after --wait seconds

A speed is a time, and other work on the Mac adds to it. On 6 December 2026 a run on request measured Library's first open at 2,000
and 5,000 songs while other tasks' builds and tests kept the Mac heavily loaded: 0.587 and 0.641 s against the 0.5 s limit, and
every tab switch twice its usual time. On an idle Mac the first open read 0.229 s, both with the 402-song Songbook of the night
before and with 1,013 songs, more than that night's. So before each speed measurement the run waits up to --wait seconds for the
Mac to be free, its own simulators aside (booted ones whose names start with --own), and when it stays busy the speed row says why.
"""

import argparse
import json
import os
import subprocess
import sys
import time

# A Mac is busy when any of these fails. The two floors are chosen for the run's load (two simulators at once on a 24 GB Mac, builds
# that take most cores), not measured: half the CPU left idle over the sample, and 8 GiB the system counts as available
# (kern.memorystatus_level, a percentage of hw.memsize) with memory pressure at normal.
NEED_MEMORY_GIB = 8
MIN_IDLE_PERCENT = 50
CPU_SAMPLE_SECONDS = 10
# A booted simulator or one of these running is another task's build or test, which would share the Mac with the measurement.
# A task's run also leaves its simulator booted afterwards: reading() has task_simulator.sh shut down those that waited their 10 minutes.
BUILD_TOOLS = ("xcodebuild", "swift-build", "swift-test")


def command(args, timeout=60):
    """The output of a command, or None when it failed or did not answer in time."""
    try:
        done = subprocess.run(args, capture_output=True, text=True, timeout=timeout)
    except (OSError, subprocess.TimeoutExpired):
        return None
    return done.stdout if done.returncode == 0 else None


def reading():
    """This Mac's load now, from the system's own tools. A tool that gives nothing leaves its field None."""
    command(["sh", os.path.join(os.path.dirname(os.path.abspath(__file__)), "task_simulator.sh"), "expire"])
    booted = None
    listed = command(["xcrun", "simctl", "list", "devices", "booted", "-j"])
    try:
        booted = [d["name"] for devices in json.loads(listed)["devices"].values() for d in devices if d.get("state") == "Booted"]
    except (TypeError, ValueError, KeyError):
        pass
    processes = command(["ps", "-A", "-o", "comm="])
    builds = None if processes is None else sorted(os.path.basename(p.strip()) for p in processes.splitlines()
                                                    if os.path.basename(p.strip()) in BUILD_TOOLS)
    idle = None
    # top's first sample covers no time; the second covers the CPU_SAMPLE_SECONDS between them.
    sampled = command(["top", "-l", "2", "-n", "0", "-s", str(CPU_SAMPLE_SECONDS)], timeout=CPU_SAMPLE_SECONDS + 60)
    usage = [line for line in (sampled or "").splitlines() if line.startswith("CPU usage:")]
    if usage:
        try:
            idle = float(usage[-1].rsplit(",", 1)[1].split("%")[0])
        except (IndexError, ValueError):
            pass
    level = pressure = memory = None
    memory_lines = (command(["sysctl", "-n", "kern.memorystatus_level", "kern.memorystatus_vm_pressure_level", "hw.memsize"]) or "").split()
    if len(memory_lines) == 3 and all(v.isdigit() for v in memory_lines):
        level, pressure, memory = (int(v) for v in memory_lines)
    return {"booted": booted, "builds": builds, "idle": idle,
            "available_gib": None if level is None else round(memory * level / 100 / 2**30, 1), "pressure": pressure}


def why_busy(r, own=None):
    """The reasons a reading is too busy for the run, in words; empty when the Mac is free. A booted simulator whose name starts with own
    is the run's own and does not count."""
    why = []
    booted = r["booted"] if r["booted"] is None or own is None else [n for n in r["booted"] if not n.startswith(own)]
    if booted is None:
        why.append("simctl did not list the booted simulators")
    elif booted:
        why.append(f"{len(booted)} {'simulator is' if len(booted) == 1 else 'simulators are'} booted ({', '.join(booted)})")
    if r["builds"] is None:
        why.append("ps did not list the processes")
    elif r["builds"]:
        why.append(f"{', '.join(r['builds'])} running")
    if r["idle"] is None:
        why.append("top did not read the CPU")
    elif r["idle"] < MIN_IDLE_PERCENT:
        why.append(f"CPU {r['idle']:.0f}% idle, under {MIN_IDLE_PERCENT}%")
    if r["available_gib"] is None:
        why.append("sysctl did not read the memory")
    else:
        if r["pressure"] != 1:     # 1 is normal; 2 warning, 4 critical
            why.append(f"memory pressure level {r['pressure']}")
        if r["available_gib"] < NEED_MEMORY_GIB:
            why.append(f"{r['available_gib']} GiB of memory available, under {NEED_MEMORY_GIB}")
    return why


def quiet(wait, own=None, poll=60, clock=time.time, sleep=time.sleep, read=reading):
    """Waits until the Mac is free for a speed measurement, looking every poll seconds; returns (0, the line that says so) once it is, or
    (1, the line naming why) when it is still busy after wait seconds."""
    start = clock()
    while True:
        busy = why_busy(read(), own)
        waited = round(clock() - start)
        if not busy:
            return 0, f"the Mac is quiet for the speed measurement after {waited} s"
        if waited >= wait:
            return 1, f"the Mac was still busy after {waited} s: {'; '.join(busy)}"
        print(f"the Mac is busy: {'; '.join(busy)}; it looks again in {poll} s", file=sys.stderr)
        sleep(max(0, min(poll, start + wait - clock())))


def main(argv):
    parser = argparse.ArgumentParser(prog="mac_quiet.py", description="Waits for this Mac to be free before a speed measurement.")
    parser.add_argument("--wait", type=int, required=True)
    parser.add_argument("--poll", type=int, default=60)
    parser.add_argument("--own")
    a = parser.parse_args(argv)
    status, said = quiet(a.wait, a.own, a.poll)
    print(said)
    return status


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
