"""Boots a simulator and waits until its own system processes are quiet, so that a speed measurement does not share the Mac with them.

  settle_simulator.py <udid>    boots it (xcrun simctl bootstatus -b) and returns once its processes used less than QUIET_PERCENT of one
                                core over the last WINDOW seconds, or after LIMIT seconds; prints how long that took

task_simulator.sh waits with it before it shuts down a new base simulator. The nightly speed stage (nightly_ui_tests.sh) measures on clones of a simulator that has never been booted. On its first boot a simulator
indexes its system apps' widgets and App Intents after `bootstatus` says it has booted: on 27 November 2026 a new iPhone 18 Pro's processes
(STExtractionService, widget extensions, sharingd, linkd and others) used 5 to 8 of the Mac's 10 cores for the first 140 s, then under a
third of one. That night testLibraryAt2000Songs, the first test on the Release clone, ran inside that time: its five runs read 0.43 to
0.67 s for Library's first open, where the same app reads 0.21 to 0.25 s on a quiet simulator, and failed the stage (issue #837).

A simulator's processes are its launchd_sim (whose command line names the simulator's id) and everything under it. A process that ended
inside the window takes its CPU time with it, so a window can read a little low; the next one reads it again.
"""
import subprocess
import sys
import time

QUIET_PERCENT = 50   # of one core: a settled simulator read 15 to 33% (27 November 2026), one doing its first-boot work 360 to 870%
WINDOW = 30          # seconds the simulator stays under QUIET_PERCENT before it counts as settled
STEP = 5             # seconds between readings, and the longest ps may take to answer a reading that ends a window
LIMIT = 900          # seconds after which the measurements go ahead anyway, and the log says the simulator did not settle
BOOT_LIMIT = 600     # seconds bootstatus may take to boot it


def seconds(cpu):
    """ps's TIME column in seconds: macOS prints minutes and seconds, past an hour too (1638:17.64)."""
    minutes, _, secs = cpu.rpartition(":")
    return int(minutes or 0) * 60 + float(secs)


def simulator_cpu(ps_text, udid):
    """{pid: CPU seconds} of the simulator's processes in `ps -axww -o pid=,ppid=,time=,args=` output, or None when it has no launchd_sim."""
    procs = {}
    for line in ps_text.splitlines():
        fields = line.split(None, 3)
        if len(fields) == 4 and fields[0].isdigit() and fields[1].isdigit():
            procs[int(fields[0])] = (int(fields[1]), seconds(fields[2]), fields[3])
    # Its command line reads "launchd_sim <home>/Library/Developer/CoreSimulator/Devices/<udid>/data/var/run/launchd_bootstrap.plist".
    roots = [pid for pid, (_, _, args) in procs.items() if args.split(" ", 1)[0].endswith("launchd_sim") and f"/{udid}/" in args]
    if not roots:
        return None
    children = {}
    for pid, (ppid, _, _) in procs.items():
        children.setdefault(ppid, []).append(pid)
    found, todo = {}, list(roots)
    while todo:
        pid = todo.pop()
        if pid not in found:
            found[pid] = procs[pid][1]
            todo.extend(children.get(pid, []))
    return found


def busy_percent(before, after, elapsed):
    """The share of one core, in percent, the processes of `after` used since `before` was read `elapsed` seconds earlier."""
    used = sum(max(0.0, cpu - before.get(pid, 0.0)) for pid, cpu in after.items())
    return used / elapsed * 100


def settle(udid, read, clock=time.monotonic, sleep=time.sleep):
    """Waits until the simulator's processes stay under QUIET_PERCENT for WINDOW seconds. `read` returns `ps` output. Returns (settled,
    seconds waited, the last window's percent or None when no window was read whole), or None when the simulator has no processes."""
    start = clock()
    readings = []
    percent = None
    while True:
        asked = clock()
        text = read()
        now = clock()
        found = simulator_cpu(text, udid)
        if found is None:
            return None
        # ps reads the processes one after another, so a reading's numbers come from anywhere in its run. Dated when ps answers, a reading
        # that starts a window can only make it read busier, never quieter. One that ends a window can make it read quieter by up to its
        # run's length: while a simulator boots, ps can take over a minute (86 s on 27 November 2026), so after a reading slower than a
        # step the window starts again from it.
        if now - asked > STEP:
            readings.clear()
        readings.append((now, found))
        while len(readings) > 1 and now - readings[1][0] >= WINDOW:
            readings.pop(0)
        then, before = readings[0]
        if now - then >= WINDOW:
            percent = busy_percent(before, found, now - then)
            if percent < QUIET_PERCENT:
                return True, now - start, percent
        if now - start >= LIMIT:
            return False, now - start, percent
        sleep(STEP)


def ps():
    return subprocess.run(["ps", "-axww", "-o", "pid=,ppid=,time=,args="], capture_output=True, text=True).stdout


if __name__ == "__main__":
    udid = sys.argv[1]
    booted = subprocess.run(["xcrun", "simctl", "bootstatus", udid, "-b"], capture_output=True, text=True, timeout=BOOT_LIMIT)
    if booted.returncode != 0:
        sys.exit(f"simulator {udid} did not boot: {booted.stderr.strip() or booted.stdout.strip()}")
    result = settle(udid, ps)
    if result is None:
        print(f"simulator {udid}: found none of its processes, so nothing to wait for")
    elif result[0]:
        print(f"simulator {udid} settled {result[1]:.0f} s after it booted ({result[2]:.0f}% of a core over its last {WINDOW} s)")
    else:
        last = f"{result[2]:.0f}% of a core over its last {WINDOW} s" if result[2] is not None else f"no {WINDOW} s of quick readings"
        print(f"simulator {udid} did not settle in {LIMIT} s ({last}); measuring anyway")
