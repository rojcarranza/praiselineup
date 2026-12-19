"""Which Mac runs the night's full run (PLS-993): nightly_ui_tests.sh asks it before a full run of origin/main.

  nightly_pick.py free                                              prints this Mac's reading; exits 0 when it is free, 1 when it is busy
  nightly_pick.py turn <owner/repo> <commit> <target url> <mac> --claim-life <s> [--wait <s>] [--poll <s>] [--again]
                                                                    prints what it decided; exits 0 when this Mac runs the commit, 3 when
                                                                    another run has it, 4 when GitHub could not be reached
  nightly_pick.py release <owner/repo> <commit> <target url> <mac>  ends this Mac's claim when its run ended without a result
  nightly_pick.py quiet --wait <s> [--poll <s>] [--own <name>]      waits while the Mac is busy, before a speed measurement; prints
                                                                    what it found; exits 0 once the Mac is quiet, 1 when it was still
                                                                    busy after --wait seconds

Every Mac with the nightly job starts it at 1:00 AM. They share no folder, so they meet on GitHub, in the commit status nightly/full-run
that each run already puts on the commit it tested. Before it starts, a run puts a pending one there, "Running on <mac>, claim <id>": its
claim. The oldest live claim wins, so two Macs that claim the same commit within the same seconds still agree on one; the other stands
down and puts the winner's words back on top, so the commit page names the Mac that runs it. A claim lives as long as a run can
(--claim-life, the run's total limit and its cleanup), so a Mac that died mid-run holds the commit only that long, and a run that ended
without a result releases it at once (release, an error status), so the next start tests the commit again.

turn --wait <s> is the scheduled start: while this Mac is busy it claims nothing and looks again every --poll seconds, and it stands down
as soon as another Mac claims the commit or a run finishes it. When <s> seconds have gone and no Mac has claimed it, it claims it busy or
not, so the night still gets its run. Without --wait, a run on request, it does not look at the Mac's load. --again claims the commit
whatever GitHub says. A Mac that cannot reach GitHub claims nothing: its run could not fetch main, post its result or build the server.

quiet is the speed stage's (PLS-1003): a speed is a time, and other work on the Mac adds to it. On 6 December 2026 a run on request
measured Library's first open at 2,000 and 5,000 songs while other tasks' builds and tests kept the Mac heavily loaded: 0.587 and
0.641 s against the 0.5 s limit, and every tab switch twice its usual time. On an idle Mac the first open read 0.229 s, both with
the 402-song Songbook of the night before and with 1,013 songs, more than that night's. So before each speed measurement the run waits up to
--wait seconds for the Mac to be free by the same reading as the start, its own simulators aside (booted ones whose names start
with --own), and when it stays busy the speed row says why.
"""

import argparse
import base64
import binascii
import datetime
import json
import os
import subprocess
import sys
import time
import uuid

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from nightly_summary import STATUS_CONTEXT, send_status  # noqa: E402

# A Mac is busy for the run when any of these fails. The run boots two simulators at once in the journey, and with PL_NIGHTLY_UI_LANES=together one per UI stage, which on a 24 GB Mac with
# nothing else running put memory at the warning level for about 2 hours (ios/README.md), and its builds take most cores. The two
# floors are chosen for that load, not measured: half the CPU left idle over the sample, and 8 GiB the system counts as available
# (kern.memorystatus_level, a percentage of hw.memsize) with memory pressure at normal.
NEED_MEMORY_GIB = 8
MIN_IDLE_PERCENT = 50
CPU_SAMPLE_SECONDS = 10
# A booted simulator or one of these running is another task's build or test, which would share the Mac with the run for hours.
BUILD_TOOLS = ("xcodebuild", "swift-build", "swift-test")
# Seconds between a claim and reading it back: a Mac that claimed in the same seconds is listed by then, so both see both claims.
SETTLE_SECONDS = 5
FINISHED = ("success", "failure")


class GitHubError(Exception):
    pass


def command(args, timeout=60):
    """The output of a command, or None when it failed or did not answer in time."""
    try:
        done = subprocess.run(args, capture_output=True, text=True, timeout=timeout)
    except (OSError, subprocess.TimeoutExpired):
        return None
    return done.stdout if done.returncode == 0 else None


def reading():
    """This Mac's load now, from the system's own tools. A tool that gives nothing leaves its field None."""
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


def statuses(slug, commit):
    """The commit's nightly/full-run statuses, oldest first, as GitHub lists them."""
    # gh-axi rewrites a JSON answer into its own text form but passes a plain string through, so the list comes out as one base64 line.
    out = subprocess.run(["gh-axi", "api", f"/repos/{slug}/commits/{commit}/statuses?per_page=100", "--jq",
                          f'map(select(.context == "{STATUS_CONTEXT}") | {{id, state, description, target_url, created_at}}) | @base64'],
                         capture_output=True, text=True)
    if out.returncode != 0:
        raise GitHubError(" ".join((out.stdout + out.stderr).split()) or f"gh-axi exited with status {out.returncode}")
    try:
        listed = json.loads(base64.b64decode(out.stdout.strip(), validate=True))
    except (binascii.Error, ValueError) as e:
        raise GitHubError(f"gh-axi's answer was not the list of statuses: {e}")
    return sorted(listed, key=lambda s: s["id"])


def age(status, now):
    created = datetime.datetime.strptime(status["created_at"], "%Y-%m-%dT%H:%M:%SZ").replace(tzinfo=datetime.timezone.utc)
    return now - created.timestamp()


def standing(listed, now, claim_life):
    """("done", status) when a run finished the commit, ("claimed", status) for the oldest live claim since the last release,
    else ("free", None)."""
    finished = [s for s in listed if s["state"] in FINISHED]
    if finished:
        return "done", finished[-1]
    released = max((i for i, s in enumerate(listed) if s["state"] == "error"), default=-1)
    live = [s for s in listed[released + 1:] if s["state"] == "pending" and age(s, now) < claim_life]
    return ("claimed", live[0]) if live else ("free", None)


def put(slug, commit, state, description, url):
    ok, why = send_status(slug, commit, state, description, url)
    if not ok:
        raise GitHubError(why or "gh-axi said nothing")


def claim(slug, commit, url, mine, claim_life, clock=time.time, sleep=time.sleep):
    """Puts this Mac's claim on the commit and reads it back: (True, its status) when it is the oldest live claim, else (False, the
    status that holds the commit), after putting that status back on top when this claim had covered it."""
    put(slug, commit, "pending", mine, url)
    for _ in range(3):
        sleep(SETTLE_SECONDS)
        listed = statuses(slug, commit)
        if any(s["description"] == mine for s in listed):
            break
    else:
        raise GitHubError("GitHub did not list this Mac's claim")
    state, holder = standing(listed, clock(), claim_life)
    if holder is None:
        # Another Mac's run released its own claim after this one was made, which reads as releasing this one too: claim again.
        raise GitHubError("a release came in as the claim was made")
    if state == "claimed" and holder["description"] == mine:
        return True, holder
    if listed[-1]["description"] == mine:
        put(slug, commit, holder["state"], holder["description"], holder["target_url"])
    return False, holder


def turn(slug, commit, url, mac, claim_life, wait=None, poll=300, again=False, clock=time.time, sleep=time.sleep, read=reading):
    """Decides whether this Mac runs the commit; returns the exit status and the line that says why."""
    short = commit[:7]
    mine = f"Running on {mac}, claim {uuid.uuid4().hex[:8]}"
    deadline = clock() + (wait or 0)
    while True:
        busy = []
        try:
            if again:
                put(slug, commit, "pending", mine, url)
                return 0, f"{mac} claimed {short} again (--again) and runs it"
            state, holder = standing(statuses(slug, commit), clock(), claim_life)
            if state == "done":
                return 3, f"{short} already has a nightly result on GitHub ({holder['state']}: {holder['description']}); nothing to do"
            if state == "claimed":
                return 3, f"{short} is already claimed on GitHub ({holder['description']}); {mac} stands down"
            if wait is not None:
                busy = why_busy(read())
            if not busy or clock() >= deadline:
                won, holder = claim(slug, commit, url, mine, claim_life, clock, sleep)
                if won:
                    return 0, f"{mac} claimed {short} and runs it" + (f", busy as it is after waiting: {'; '.join(busy)}" if busy else "")
                return 3, f"another run claimed {short} first ({holder['description']}); {mac} stands down"
            print(f"{mac} is busy: {'; '.join(busy)}; it looks again in {poll} s", file=sys.stderr)
        except GitHubError as e:
            if clock() >= deadline:
                return 4, f"{mac} could not reach GitHub to claim {short}, so it did not start the run: {e}"
            print(f"{mac} could not reach GitHub ({e}); it tries again in {poll} s", file=sys.stderr)
        sleep(max(0, min(poll, deadline - clock())))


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
    parser = argparse.ArgumentParser(prog="nightly_pick.py", description="Which Mac runs the night's full run.")
    sub = parser.add_subparsers(dest="cmd", required=True)
    sub.add_parser("free")
    for name in ("turn", "release"):
        p = sub.add_parser(name)
        for field in ("slug", "commit", "url", "mac"):
            p.add_argument(field)
    t = sub.choices["turn"]
    t.add_argument("--wait", type=int)
    t.add_argument("--poll", type=int, default=300)
    t.add_argument("--claim-life", type=int, required=True)
    t.add_argument("--again", action="store_true")
    q = sub.add_parser("quiet")
    q.add_argument("--wait", type=int, required=True)
    q.add_argument("--poll", type=int, default=60)
    q.add_argument("--own")
    a = parser.parse_args(argv)
    if a.cmd == "free":
        r = reading()
        busy = why_busy(r)
        print(json.dumps(r))
        print("busy: " + "; ".join(busy) if busy else "free")
        return 1 if busy else 0
    if a.cmd == "quiet":
        status, said = quiet(a.wait, a.own, a.poll)
        print(said)
        return status
    if a.cmd == "turn":
        status, said = turn(a.slug, a.commit, a.url, a.mac, a.claim_life, wait=a.wait, poll=a.poll, again=a.again)
        print(said)
        return status
    try:
        put(a.slug, a.commit, "error", f"The run on {a.mac} ended without a result; the next start tests it again", a.url)
    except GitHubError as e:
        print(e)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
