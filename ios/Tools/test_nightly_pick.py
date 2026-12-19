#!/usr/bin/env python3
"""Tests for which Mac runs the night's full run: nightly_pick.py, and the start of nightly_ui_tests.sh that asks it.

Intent (PLS-993, the captain's words: "For nightly run in praise lineup, we can run in firstmate or thirdmate which has capacity and no
busy to run to make sure it would run"): every Mac with the nightly job starts it at 1:00 AM (PLS-994), and the newest main gets one
full run, on a Mac that is free when it begins. So:
- a Mac with a simulator booted, a build running or its CPU taken is busy, and a quiet one is free, read from the Mac's own tools;
- at the scheduled start the free Mac claims the commit on GitHub and runs it, and the busy Mac waits, then stands down once it sees
  that claim, running nothing;
- two Macs that claim in the same seconds agree on one, and the commit's page names the Mac that runs it;
- when the Mac is still busy at the end of the wait and no other Mac has claimed the commit, it runs it anyway, so the night still
  gets its run;
- a commit a run finished is not run again, and a claim whose run ended without a result, or older than any run can last, no longer
  holds the commit;
- a scheduled start that cannot reach GitHub does not start, and says so in a notification and in last-start.

Intent (PLS-1003): on 6 December 2026 a run on request measured Library's first open at 0.587 and 0.641 s, failing the 0.5 s limit,
while other tasks' builds and tests loaded the Mac; on the idle Mac main read 0.229 s. So the speed stage measures once the Mac is free
by the same reading, its own clones aside, waiting for it up to a limit, and when it is still busy the speed row says why.

The readings are a 64 GB Mac's own: top, sysctl, ps and simctl as they answered on 6 December 2026, once with another build's iPad
simulator booted and its xcodebuild running, and once with twelve busy processes taking the CPU. GitHub is a stand-in gh-axi that keeps
the commit statuses in a file, in the shape GitHub's API gives them, and filters them through jq as gh-axi's --jq does; nothing reaches
GitHub. The two-Mac tests run the real nightly_ui_tests.sh as test_nightly_stop.py's ScratchCheckouts do, each Mac with its own clone
and nightly folder. Run with: python3 ios/Tools/test_nightly_pick.py
"""

import contextlib
import datetime
import fcntl
import io
import json
import os
import shutil
import subprocess
import tempfile
import time
import unittest
from unittest import mock

import nightly_pick
from test_nightly_stop import ScratchCheckouts, end_group, write

SLUG = "example/praiselineup"
GITHUB_URL = f"https://github.com/{SLUG}.git"
RESULTS = f"https://github.com/{SLUG}/issues/690"
COMMIT = "b86754d138ce92199e168a3b6d1ae9674c4ccada"
CLAIM_LIFE = 32400 + 1800    # what nightly_ui_tests.sh passes: its default total limit and half an hour for its cleanup

# top -l 2 -n 0 -s 3 on the 64 GB Mac; the second sample is the one that covers time.
TOP_QUIET = """Processes: 1129 total, 14 running, 1115 sleeping, 5689 threads
2026/12/06 16:36:53
Load Avg: 5.91, 34.61, 119.69
CPU usage: 16.52% user, 17.63% sys, 65.84% idle
SharedLibs: 824M resident, 146M data, 173M linkedit.
MemRegions: 912609 total, 10G resident, 12G private, 9048M shared.
PhysMem: 56G used (5964M wired, 4363M compressor), 7447M unused.
VM: 571T vsize, 57G framework vsize, 630230(0) swapins, 3473985(0) swapouts.
Networks: packets: 820840192/1014G in, 214474796/127G out.
Disks: 230248909/17T read, 365605134/7074G written.


Processes: 1132 total, 4 running, 1128 sleeping, 5677 threads
2026/12/06 16:36:56
Load Avg: 5.91, 34.61, 119.69
CPU usage: 17.32% user, 11.46% sys, 71.20% idle
SharedLibs: 824M resident, 146M data, 173M linkedit.
MemRegions: 244 total, 16M resident, 12G private, 9523M shared.
PhysMem: 56G used (5379M wired, 4363M compressor), 7471M unused.
VM: 572T vsize, 57G framework vsize, 630230(0) swapins, 3473985(0) swapouts.
Networks: packets: 820847173/1014G in, 214495643/127G out.
Disks: 230249068/17T read, 365605868/7074G written.
"""
# The same Mac with twelve `yes > /dev/null` running, one for each core.
TOP_CPU_TAKEN = """Processes: 853 total, 19 running, 3 stuck, 831 sleeping, 4951 threads
2026/12/06 16:40:28
Load Avg: 52.85, 73.05, 119.42
CPU usage: 14.36% user, 85.16% sys, 0.46% idle
SharedLibs: 839M resident, 147M data, 175M linkedit.
MemRegions: 859488 total, 8193M resident, 498M private, 8192M shared.
PhysMem: 39G used (4876M wired, 4292M compressor), 24G unused.
VM: 450T vsize, 57G framework vsize, 630278(0) swapins, 3473985(0) swapouts.
Networks: packets: 821122330/1014G in, 215176903/129G out.
Disks: 230271446/17T read, 365754192/7076G written.


Processes: 853 total, 16 running, 837 sleeping, 4901 threads
2026/12/06 16:40:32
Load Avg: 52.85, 73.05, 119.42
CPU usage: 9.59% user, 88.77% sys, 1.63% idle
SharedLibs: 839M resident, 147M data, 175M linkedit.
MemRegions: 0 total, 0B resident, 498M private, 8192M shared.
PhysMem: 39G used (4876M wired, 4292M compressor), 24G unused.
VM: 450T vsize, 57G framework vsize, 630278(0) swapins, 3473985(0) swapouts.
Networks: packets: 821123895/1014G in, 215178780/129G out.
Disks: 230271559/17T read, 365754440/7076G written.
"""
# sysctl -n kern.memorystatus_level kern.memorystatus_vm_pressure_level hw.memsize: 84% of 64 GiB available, pressure normal.
SYSCTL_64GB = "84\n1\n68719476736\n"
# xcrun simctl list devices booted -j, without each device's data and log paths.
SIMCTL_ONE_BOOTED = """{
  "devices" : {
    "com.apple.CoreSimulator.SimRuntime.iOS-27-0" : [
      {
        "udid" : "A085634E-C9BF-4898-A088-DC3751CBB3C4",
        "lastUsedAt" : "2026-12-06T15:26:14Z",
        "isAvailable" : true,
        "deviceTypeIdentifier" : "com.apple.CoreSimulator.SimDeviceType.iPad-Pro-11-inch-M5-12GB",
        "state" : "Booted",
        "name" : "PL-be4b9f3c iPad Pro 11-inch (M5)"
      }
    ],
    "com.apple.CoreSimulator.SimRuntime.iOS-27-2" : [

    ],
    "com.apple.CoreSimulator.SimRuntime.iOS-27-1" : [

    ]
  }
}
"""
SIMCTL_NONE_BOOTED = """{
  "devices" : {
    "com.apple.CoreSimulator.SimRuntime.iOS-27-0" : [

    ],
    "com.apple.CoreSimulator.SimRuntime.iOS-27-2" : [

    ],
    "com.apple.CoreSimulator.SimRuntime.iOS-27-1" : [

    ]
  }
}
"""
# ps -A -o comm=, its first lines, then the xcodebuild of the build that was running.
PS_QUIET = """/sbin/launchd
/usr/libexec/logd
/usr/libexec/UserEventAgent
/System/Library/Frameworks/CoreServices.framework/Versions/A/Frameworks/FSEvents.framework/Versions/A/Support/fseventsd
/System/Library/CoreServices/powerd.bundle/powerd
/usr/libexec/IOMFB_bics_daemon
"""
PS_BUILDING = PS_QUIET + "/Applications/Xcode.app/Contents/Developer/usr/bin/xcodebuild\n"
BUSY = {"top.txt": TOP_QUIET, "sysctl.txt": SYSCTL_64GB, "simctl.json": SIMCTL_ONE_BOOTED, "ps.txt": PS_BUILDING}
CPU_TAKEN = {"top.txt": TOP_CPU_TAKEN, "sysctl.txt": SYSCTL_64GB, "simctl.json": SIMCTL_NONE_BOOTED, "ps.txt": PS_QUIET}
QUIET = {"top.txt": TOP_QUIET, "sysctl.txt": SYSCTL_64GB, "simctl.json": SIMCTL_NONE_BOOTED, "ps.txt": PS_QUIET}

# The Mac's tools, answering the reading nightly_pick.py takes from the files in $PL_READINGS and passing every other use to the real
# tool, which the nightly script itself runs (ps for its children, xcrun for its simulators through test_nightly_stop.py's stand-in).
READERS = {
    "top": '#!/bin/sh\ncat "$PL_READINGS/top.txt"\n',
    "sysctl": ('#!/bin/sh\ncase "$*" in "-n kern.memorystatus_level kern.memorystatus_vm_pressure_level hw.memsize") '
               'cat "$PL_READINGS/sysctl.txt" ;; *) exec /usr/sbin/sysctl "$@" ;; esac\n'),
    "ps": '#!/bin/sh\ncase "$*" in "-A -o comm=") cat "$PL_READINGS/ps.txt" ;; *) exec /bin/ps "$@" ;; esac\n',
    "xcrun": ('#!/bin/sh\ncase "$*" in "simctl list devices booted -j") cat "$PL_READINGS/simctl.json" ;; '
              '*) exec xcrun-devices "$@" ;; esac\n'),
    "scutil": '#!/bin/sh\n[ "$*" = "--get LocalHostName" ] && echo "$PL_MAC"\n',
}

# gh-axi in front of a GitHub that keeps commit statuses in the JSON file $PL_GITHUB. "api POST /repos/<slug>/statuses/<commit>" with
# --raw-field pairs adds one as GitHub does, with the next id and the time now; "api /repos/<slug>/commits/<commit>/statuses?... --jq
# <expression>" lists that commit's newest first, as GitHub does, through jq, which prints a string bare as gh's --jq does. Each call is
# a line in $PL_MARKS. With $PL_GITHUB_DOWN set it answers as gh-axi 0.1.52 does with no sign-in, on stdout, and exits 1.
GH_AXI = r'''#!/usr/bin/env python3
import datetime, fcntl, json, os, subprocess, sys
args = sys.argv[1:]
with open(os.environ["PL_MARKS"], "a") as m:
    m.write("gh-axi " + " ".join(args) + "\n")
if os.environ.get("PL_GITHUB_DOWN"):
    print("error: GitHub auth required - run `gh auth login` first\ncode: AUTH_REQUIRED")
    sys.exit(1)
with open(os.environ["PL_GITHUB"], "r+") as f:
    fcntl.flock(f, fcntl.LOCK_EX)
    store = json.load(f)
    if args[:2] == ["api", "POST"]:
        slug, commit = args[2].split("/repos/")[1].split("/statuses/")
        fields = dict(args[i + 1].split("=", 1) for i in range(3, len(args), 2) if args[i] == "--raw-field")
        now = datetime.datetime.now(datetime.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")
        store["next_id"] += 1
        status = dict(url=f"https://api.github.com/repos/{slug}/statuses/{commit}", id=store["next_id"], node_id="SC_kwDOVZhU9M8AAAAOJ1TYVg",
                      state=fields["state"], description=fields["description"], target_url=fields["target_url"],
                      context=fields["context"], created_at=now, updated_at=now, creator={"login": "rojcarranza", "type": "User"})
        store["statuses"].setdefault(commit, []).append(status)
        f.seek(0); f.truncate(); json.dump(store, f)
        print(json.dumps(status))
    elif args[0] == "api" and "/statuses?" in args[1] and args[2] == "--jq":
        commit = args[1].split("/commits/")[1].split("/")[0]
        listed = sorted(store["statuses"].get(commit, []), key=lambda s: -s["id"])
        done = subprocess.run([os.environ["PL_JQ"], "-r", args[3]], input=json.dumps(listed), text=True)  # baseline:allow-test-process: jq, as gh-axi's --jq
        sys.exit(done.returncode)
    else:
        print("error: the stand-in GitHub does not answer this call")
        sys.exit(1)
'''
# Keeps a failed run's note out of the real inbox.
INFINITARY_AXI = '#!/bin/sh\necho "infinitary-axi $*" >> "$PL_MARKS"\n'
BUILD_FAILS = '#!/bin/sh\necho "** TEST BUILD FAILED **"\nexit 65\n'


def jq():
    return shutil.which("jq") or "/usr/bin/jq"


class FakeGitHub:
    """The stand-in's file: what the test puts on GitHub before a start, and what the start left there."""

    def __init__(self, path):
        self.path = path
        with open(path, "w") as f:
            json.dump({"next_id": 60789413974, "statuses": {}}, f)   # the id of a real nightly/full-run status

    def add(self, state, description, age=0):
        created = (datetime.datetime.now(datetime.timezone.utc) - datetime.timedelta(seconds=age)).strftime("%Y-%m-%dT%H:%M:%SZ")
        with open(self.path, "r+") as f:
            fcntl.flock(f, fcntl.LOCK_EX)
            store = json.load(f)
            store["next_id"] += 1
            store["statuses"].setdefault(COMMIT, []).append(
                {"id": store["next_id"], "state": state, "description": description, "target_url": RESULTS,
                 "context": "nightly/full-run", "created_at": created, "updated_at": created})
            f.seek(0)
            f.truncate()
            json.dump(store, f)

    def listed(self, commit=COMMIT):
        """(state, description) of each status on the commit, oldest first."""
        with open(self.path) as f:
            return [(s["state"], s["description"]) for s in sorted(json.load(f)["statuses"].get(commit, []), key=lambda s: s["id"])]


def put_readings(folder, readings):
    os.makedirs(folder, exist_ok=True)
    for name, body in readings.items():
        with open(os.path.join(folder, name), "w") as f:
            f.write(body)
    return folder


class ReadsTheMac(unittest.TestCase):
    """nightly_pick.py free, with the Mac's tools answering the readings."""

    def free(self, readings):
        with tempfile.TemporaryDirectory() as tmp:
            bins = os.path.join(tmp, "bin")
            os.mkdir(bins)
            for name, body in READERS.items():
                write(os.path.join(bins, name), body)
            said = io.StringIO()
            with mock.patch.dict(os.environ, {"PATH": bins + ":" + os.environ["PATH"],
                                              "PL_READINGS": put_readings(os.path.join(tmp, "r"), readings)}), \
                    contextlib.redirect_stdout(said):
                status = nightly_pick.main(["free"])
        return status, said.getvalue().splitlines()

    def test_a_mac_with_a_simulator_booted_and_a_build_running_is_busy(self):
        status, said = self.free(BUSY)
        self.assertEqual(status, 1)
        self.assertEqual(said[-1], "busy: 1 simulator is booted (PL-be4b9f3c iPad Pro 11-inch (M5)); xcodebuild running")

    def test_a_mac_with_its_cpu_taken_is_busy(self):
        status, said = self.free(CPU_TAKEN)
        self.assertEqual(status, 1)
        self.assertEqual(said[-1], "busy: CPU 2% idle, under 50%")

    def test_a_quiet_mac_is_free(self):
        status, said = self.free(QUIET)
        self.assertEqual(status, 0, said)
        self.assertEqual(said[-1], "free")
        # top's second sample, 71.20% idle, not its first; 84% of 68719476736 bytes is 53.76 GiB.
        self.assertEqual(json.loads(said[0]), {"booted": [], "builds": [], "idle": 71.2, "available_gib": 53.8, "pressure": 1})


class Night:
    """The clock and sleep a start is given: a sleep moves the clock on at once, then does the next thing another Mac does, if any."""

    def __init__(self):
        self.start = self.now = time.time()
        self.meanwhile = []

    def clock(self):
        return self.now

    def sleep(self, seconds):
        self.now += seconds
        if self.meanwhile:
            self.meanwhile.pop(0)()


class Claims(unittest.TestCase):
    """nightly_pick's turn and claim against the stand-in GitHub, on a clock the test moves."""

    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        bins = os.path.join(tmp.name, "bin")
        os.mkdir(bins)
        for name, body in dict(READERS, **{"gh-axi": GH_AXI}).items():
            write(os.path.join(bins, name), body)
        self.github = FakeGitHub(os.path.join(tmp.name, "github.json"))
        self.readings = os.path.join(tmp.name, "readings")
        open(os.path.join(tmp.name, "marks.txt"), "w").close()
        env = mock.patch.dict(os.environ, {"PATH": bins + ":" + os.environ["PATH"], "PL_GITHUB": self.github.path, "PL_JQ": jq(),
                                           "PL_MARKS": os.path.join(tmp.name, "marks.txt"), "PL_READINGS": self.readings})
        env.start()
        self.addCleanup(env.stop)
        self.night = Night()

    def turn(self, mac, readings=QUIET, **options):
        put_readings(self.readings, readings)
        with contextlib.redirect_stderr(io.StringIO()):
            return nightly_pick.turn(SLUG, COMMIT, RESULTS, mac, CLAIM_LIFE, clock=self.night.clock, sleep=self.night.sleep, **options)

    def test_two_macs_that_claim_in_the_same_seconds_agree_on_one(self):
        a, b = "Running on mac-a, claim 0a1b2c3d", "Running on mac-b, claim 5e6f7a8b"
        b_said = []
        # mac-b claims while mac-a waits to read its own claim back, so each finds both claims when it reads.
        self.night.meanwhile.append(lambda: b_said.append(nightly_pick.claim(SLUG, COMMIT, RESULTS, b, CLAIM_LIFE,
                                                                             self.night.clock, lambda seconds: None)))
        won, holder = nightly_pick.claim(SLUG, COMMIT, RESULTS, a, CLAIM_LIFE, self.night.clock, self.night.sleep)
        self.assertTrue(won)
        self.assertEqual(holder["description"], a)
        self.assertEqual([(w, h["description"]) for w, h in b_said], [(False, a)], "mac-b must stand down for the older claim")
        self.assertEqual(self.github.listed(), [("pending", a), ("pending", b), ("pending", a)],
                         "mac-b's claim was the newest status, so it must put mac-a's words back on top")

    def test_a_busy_mac_waits_and_stands_down_when_a_free_mac_claims_the_commit(self):
        self.night.meanwhile.append(lambda: self.github.add("pending", "Running on mac-b, claim 5e6f7a8b"))
        status, said = self.turn("mac-a", BUSY, wait=7200, poll=300)
        self.assertEqual(status, 3, said)
        self.assertIn("is already claimed on GitHub (Running on mac-b, claim 5e6f7a8b); mac-a stands down", said)
        self.assertEqual(self.night.now - self.night.start, 300, "mac-a must wait one look while it is busy, not claim at once")
        self.assertEqual(self.github.listed(), [("pending", "Running on mac-b, claim 5e6f7a8b")], "the busy Mac put a status")

    def test_a_mac_still_busy_when_the_wait_ends_runs_the_commit(self):
        status, said = self.turn("mac-a", BUSY, wait=7200, poll=300)
        self.assertEqual(status, 0, said)
        self.assertIn("mac-a claimed b86754d and runs it, busy as it is after waiting: 1 simulator is booted", said)
        self.assertGreaterEqual(self.night.now - self.night.start, 7200)
        [(state, description)] = self.github.listed()
        self.assertEqual(state, "pending")
        self.assertTrue(description.startswith("Running on mac-a, claim "), description)

    def test_a_commit_a_run_finished_is_not_run_again(self):
        self.github.add("failure", "2 of 12 stages failed")   # a real run's status on this commit
        status, said = self.turn("mac-a")
        self.assertEqual(status, 3, said)
        self.assertIn("already has a nightly result on GitHub (failure: 2 of 12 stages failed)", said)
        self.assertEqual(len(self.github.listed()), 1, "a Mac put a status on a finished commit")

    def test_a_released_claim_no_longer_holds_the_commit(self):
        self.github.add("pending", "Running on mac-b, claim 5e6f7a8b")
        with contextlib.redirect_stdout(io.StringIO()):
            self.assertEqual(nightly_pick.main(["release", SLUG, COMMIT, RESULTS, "mac-b"]), 0)
        status, said = self.turn("mac-a")
        self.assertEqual(status, 0, said)
        self.assertEqual(self.github.listed()[1], ("error", "The run on mac-b ended without a result; the next start tests it again"))
        self.assertTrue(self.github.listed()[-1][1].startswith("Running on mac-a, claim "))

    def test_a_claim_older_than_a_run_can_last_no_longer_holds_the_commit(self):
        self.github.add("pending", "Running on mac-b, claim 5e6f7a8b", age=10 * 3600)    # past the 9.5 hours a run and its cleanup take
        status, said = self.turn("mac-a")
        self.assertEqual(status, 0, said)
        self.assertTrue(self.github.listed()[-1][1].startswith("Running on mac-a, claim "))


class TwoMacsAtOneAM(ScratchCheckouts):
    """The real nightly_ui_tests.sh --scheduled, as launchd starts it, on two Macs: each its own clone of one origin, which git reaches
    under its GitHub address, its own nightly folder and its own readings, and one stand-in GitHub. The build fails, so a run that
    starts ends in seconds with a result, without building a server or the app."""
    xcodebuild = BUILD_FAILS
    xcrun = READERS["xcrun"]

    def setUp(self):
        super().setUp()
        bins = os.path.join(self.tmp.name, "bin")
        for name, body in dict(READERS, **{"gh-axi": GH_AXI, "infinitary-axi": INFINITARY_AXI}).items():
            if name != "xcrun":
                write(os.path.join(bins, name), body)
        origin = os.path.join(self.tmp.name, "app-origin.git")
        self.git(self.tmp.name, "config", "--file", self.env["GIT_CONFIG_GLOBAL"], f"url.{origin}.insteadOf", GITHUB_URL)
        self.git(self.app, "remote", "set-url", "origin", GITHUB_URL)
        self.other_app = os.path.join(self.tmp.name, "app-b")
        self.git(self.tmp.name, "clone", "--quiet", GITHUB_URL, self.other_app)
        self.commit = self.git(self.app, "rev-parse", "HEAD").strip()
        self.github = FakeGitHub(os.path.join(self.tmp.name, "github.json"))
        self.env.update(PL_GITHUB=self.github.path, PL_JQ=jq(), PL_NIGHTLY_BUSY_POLL="1", PL_NIGHTLY_BUSY_WAIT="600")

    def mac(self, name, app, readings, **env):
        """Starts the scheduled run on the Mac called name; returns the process and the Mac's nightly folder."""
        home = os.path.join(self.tmp.name, f"nightly-{name}")
        marks = os.path.join(self.tmp.name, f"marks-{name}.txt")
        open(marks, "w").close()
        env = dict(self.env, PL_MAC=name, PL_NIGHTLY_HOME=home, PL_MARKS=marks,
                   PL_READINGS=put_readings(os.path.join(self.tmp.name, f"readings-{name}"), readings), **env)
        start = ["/bin/sh", os.path.join(app, "ios/Tools/nightly_ui_tests.sh"), "--scheduled"]    # as launchd starts it
        proc = subprocess.Popen(start, env=env, start_new_session=True, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)  # baseline:allow-test-process
        self.addCleanup(end_group, proc.pid)
        return proc, home

    def runs(self, home):
        folder = os.path.join(home, "runs")
        return sorted(os.listdir(folder)) if os.path.isdir(folder) else []

    def test_the_free_mac_runs_the_night_and_the_busy_mac_stands_down(self):
        busy, busy_home = self.mac("mac-a", self.app, BUSY)
        free, free_home = self.mac("mac-b", self.other_app, QUIET)
        free_status, free_out = self.finish(free, timeout=120)
        busy_status, busy_out = self.finish(busy, timeout=120)
        self.assertEqual(busy_status, 0, busy_out)
        self.assertEqual(self.runs(busy_home), [], "the busy Mac ran the night too")
        self.assertIn("mac-a is busy: 1 simulator is booted", busy_out, "the busy Mac must wait while busy")
        with open(os.path.join(busy_home, "last-start")) as f:
            self.assertIn("is already claimed on GitHub (Running on mac-b, claim", f.read())
        self.assertEqual(free_status, 1, free_out)    # the stand-in build failed, so the run failed
        [run] = self.runs(free_home)
        with open(os.path.join(free_home, "runs", run, "result")) as f:
            self.assertEqual(f.read(), f"failed {self.commit}\n")
        with open(os.path.join(free_home, "runs", run, "summary.md")) as f:
            self.assertIn("Logs and result bundles on mac-b:", f.read())
        statuses = self.github.listed(self.commit)
        self.assertEqual([s for s, _ in statuses], ["pending", "failure"], statuses)
        self.assertTrue(statuses[0][1].startswith("Running on mac-b, claim "))

    def test_a_scheduled_start_that_cannot_reach_github_does_not_start(self):
        proc, home = self.mac("mac-a", self.app, QUIET, PL_GITHUB_DOWN="1", PL_NIGHTLY_BUSY_WAIT="0")
        status, out = self.finish(proc)
        self.assertEqual(status, 1, out)
        self.assertEqual(self.runs(home), [], "a run started without a claim")
        self.assertFalse(os.path.exists(os.path.join(home, "lock")), "the lock was left behind")
        with open(os.path.join(home, "last-start")) as f:
            self.assertIn("mac-a could not reach GitHub to claim", f.read())
        with open(os.path.join(self.tmp.name, "marks-mac-a.txt")) as f:
            self.assertIn("notification: ", f.read())


class QuietForSpeed(unittest.TestCase):
    """nightly_pick's quiet, with the Mac's tools answering the readings, on a clock the test moves."""

    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        bins = os.path.join(tmp.name, "bin")
        os.mkdir(bins)
        for name, body in READERS.items():
            write(os.path.join(bins, name), body)
        self.readings = os.path.join(tmp.name, "readings")
        env = mock.patch.dict(os.environ, {"PATH": bins + ":" + os.environ["PATH"], "PL_READINGS": self.readings})
        env.start()
        self.addCleanup(env.stop)
        self.night = Night()

    def quiet(self, readings, wait):
        put_readings(self.readings, readings)
        with contextlib.redirect_stderr(io.StringIO()):
            return nightly_pick.quiet(wait, "PL-nightly run 56983 ", 60, clock=self.night.clock, sleep=self.night.sleep)

    def test_the_runs_own_clone_does_not_make_the_mac_busy(self):
        own = dict(QUIET, **{"simctl.json": SIMCTL_ONE_BOOTED.replace("PL-be4b9f3c iPad Pro 11-inch (M5)", "PL-nightly run 56983 speedtabs")})
        self.assertEqual(self.quiet(own, 900), (0, "the Mac is quiet for the speed measurement after 0 s"))
        self.assertEqual(self.night.now, self.night.start, "a quiet Mac must be measured at once")

    def test_a_busy_mac_is_measured_once_it_is_quiet(self):
        self.night.meanwhile.append(lambda: put_readings(self.readings, QUIET))
        self.assertEqual(self.quiet(CPU_TAKEN, 900), (0, "the Mac is quiet for the speed measurement after 60 s"))

    def test_a_mac_still_busy_after_the_wait_is_measured_and_named_busy(self):
        self.assertEqual(self.quiet(BUSY, 900), (1, "the Mac was still busy after 900 s: 1 simulator is booted "
                                                    "(PL-be4b9f3c iPad Pro 11-inch (M5)); xcodebuild running"))
        self.assertEqual(self.night.now - self.night.start, 900, "the wait must end at its limit")


# speed_baseline.py check in front of the tested commit's results: a passing row whose detail is its fifth argument, the words the run
# gave it about the Mac's load.
SPEED_ROW_OF_BUSY = ("#!/usr/bin/env python3\nimport sys\nprint('Speed: launch, memory, stage opening, tab switches, Library at 2,000 and "
                     "5,000 songs\\tpassed\\t10\\t0\\t0\\t' + sys.argv[5])\n")


class SpeedStageOnTheMacsLoad(ScratchCheckouts):
    """The real nightly_ui_tests.sh --only speed, reading this Mac's load from its tools; every build and test passes at once. The
    stop tests run with no quiet wait, PL_NIGHTLY_QUIET_WAIT 0, so each measurement reads the Mac once."""
    only = "speed"
    xcrun = READERS["xcrun"]
    app_files = {"ios/Tools/speed_baseline.py": SPEED_ROW_OF_BUSY}

    def speed_row(self, readings):
        bins = os.path.join(self.tmp.name, "bin")
        for name in ("top", "sysctl", "ps"):
            write(os.path.join(bins, name), READERS[name])
        env = dict(self.env, PL_READINGS=put_readings(os.path.join(self.tmp.name, "readings"), readings))
        status, out = self.finish(self.start(env))
        self.assertEqual(status, 0, out)
        [row] = [r for r in self.stages() if r[0].startswith("Speed")]
        return row[5] if len(row) > 5 else ""

    def test_a_speed_measured_on_a_busy_mac_says_why(self):
        self.assertEqual(self.speed_row(CPU_TAKEN), "speed: the Mac was still busy after 0 s: CPU 2% idle, under 50%; "
                                                    "speed-tabs: the Mac was still busy after 0 s: CPU 2% idle, under 50%")

    def test_a_speed_measured_on_a_quiet_mac_says_nothing_of_load(self):
        self.assertEqual(self.speed_row(QUIET), "")


if __name__ == "__main__":
    unittest.main()
