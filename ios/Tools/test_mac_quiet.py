#!/usr/bin/env python3
"""Tests for mac_quiet.py, the speed stage's wait for a Mac that is free of other work.

Intent (PLS-1003): on 6 December 2026 a run on request measured Library's first open at 0.587 and 0.641 s, failing the 0.5 s limit,
while other tasks' builds and tests loaded the Mac; on the idle Mac main read 0.229 s. So the speed stage measures once the Mac is
free, its own clones aside, waiting for it up to a limit, and when it is still busy the speed row says why.

The readings are a 64 GB Mac's own: top, sysctl, ps and simctl as they answered on 6 December 2026, once with another build's iPad
simulator booted and its xcodebuild running, and once with twelve busy processes taking the CPU. Run with: python3 ios/Tools/test_mac_quiet.py
"""

import contextlib
import functools
import io
import os
import shutil
import subprocess
import tempfile
import time
import unittest
from unittest import mock

import mac_quiet
from test_nightly_stop import ScratchCheckouts, write
from test_task_simulator import BUSY_ID, BUSY_UDID, LINE_LIST, OPEN_ID, TOOLS, LineOfRuns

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

# The Mac's tools, answering the reading mac_quiet.py takes from the files in $PL_READINGS and passing every other use to the real
# tool (in the run tests, test_nightly_stop.py's stand-in for its simulators).
READERS = {
    "top": '#!/bin/sh\ncat "$PL_READINGS/top.txt"\n',
    "sysctl": ('#!/bin/sh\ncase "$*" in "-n kern.memorystatus_level kern.memorystatus_vm_pressure_level hw.memsize") '
               'cat "$PL_READINGS/sysctl.txt" ;; *) exec /usr/sbin/sysctl "$@" ;; esac\n'),
    "ps": '#!/bin/sh\ncase "$*" in "-A -o comm=") cat "$PL_READINGS/ps.txt" ;; *) exec /bin/ps "$@" ;; esac\n',
    "xcrun": ('#!/bin/sh\ncase "$*" in "simctl list devices booted -j") cat "$PL_READINGS/simctl.json" ;; '
              '*) exec xcrun-devices "$@" ;; esac\n'),
}


class Clock:
    """The clock and sleep the wait is given: a sleep moves the clock on at once."""

    def __init__(self):
        self.start = self.now = time.time()
        self.meanwhile = []

    def clock(self):
        return self.now

    def sleep(self, seconds):
        self.now += seconds
        if self.meanwhile:
            self.meanwhile.pop(0)()


def put_readings(folder, readings):
    os.makedirs(folder, exist_ok=True)
    for name, body in readings.items():
        with open(os.path.join(folder, name), "w") as f:
            f.write(body)
    return folder


class OnAMac(unittest.TestCase):
    """mac_quiet with the Mac's tools answering the readings."""

    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        bins = os.path.join(tmp.name, "bin")
        self.readings = os.path.join(tmp.name, "readings")
        os.mkdir(bins)
        for name, body in READERS.items():
            write(os.path.join(bins, name), body)
        env = mock.patch.dict(os.environ, {"PATH": bins + ":" + os.environ["PATH"], "PL_READINGS": self.readings, "HOME": tmp.name})
        env.start()
        self.addCleanup(env.stop)
        self.night = Clock()

    def read(self, readings):
        put_readings(self.readings, readings)

    def command(self, readings):
        """mac_quiet.py --wait 0: its exit status and the line it prints."""
        self.read(readings)
        said = io.StringIO()
        # The test's clock: the line counts the seconds since the first look, and a look at a loaded Mac can take one.
        timed = functools.partial(mac_quiet.quiet, clock=self.night.clock, sleep=self.night.sleep)
        with contextlib.redirect_stdout(said), mock.patch.object(mac_quiet, "quiet", timed):
            status = mac_quiet.main(["--wait", "0"])
        return status, said.getvalue().strip()

    def test_a_mac_with_a_simulator_booted_and_a_build_running_is_busy(self):
        self.assertEqual(self.command(BUSY), (1, "the Mac was still busy after 0 s: 1 simulator is booted "
                                                 "(PL-be4b9f3c iPad Pro 11-inch (M5)); xcodebuild running"))

    def test_a_mac_with_its_cpu_taken_is_busy(self):
        self.assertEqual(self.command(CPU_TAKEN), (1, "the Mac was still busy after 0 s: CPU 2% idle, under 50%"))

    def test_a_quiet_mac_is_free(self):
        self.assertEqual(self.command(QUIET), (0, "the Mac is quiet for the speed measurement after 0 s"))
        # top's second sample, 71.20% idle, not its first; 84% of 68719476736 bytes is 53.76 GiB.
        self.assertEqual(mac_quiet.reading(), {"booted": [], "builds": [], "idle": 71.2, "available_gib": 53.8, "pressure": 1})

    def quiet(self, readings, wait):
        self.read(readings)
        with contextlib.redirect_stderr(io.StringIO()):
            return mac_quiet.quiet(wait, "PL-nightly run 56983 ", 60, clock=self.night.clock, sleep=self.night.sleep)

    def test_the_runs_own_clone_does_not_make_the_mac_busy(self):
        own = dict(QUIET, **{"simctl.json": SIMCTL_ONE_BOOTED.replace("PL-be4b9f3c iPad Pro 11-inch (M5)", "PL-nightly run 56983 speedtabs")})
        self.assertEqual(self.quiet(own, 900), (0, "the Mac is quiet for the speed measurement after 0 s"))
        self.assertEqual(self.night.now, self.night.start, "a quiet Mac must be measured at once")

    def test_a_busy_mac_is_measured_once_it_is_quiet(self):
        self.night.meanwhile.append(lambda: self.read(QUIET))
        self.assertEqual(self.quiet(CPU_TAKEN, 900), (0, "the Mac is quiet for the speed measurement after 60 s"))

    def test_a_mac_still_busy_after_the_wait_is_measured_and_named_busy(self):
        self.assertEqual(self.quiet(BUSY, 900), (1, "the Mac was still busy after 900 s: 1 simulator is booted "
                                                    "(PL-be4b9f3c iPad Pro 11-inch (M5)); xcodebuild running"))
        self.assertEqual(self.night.now - self.night.start, 900, "the wait must end at its limit")


class SimulatorsThatWaited(LineOfRuns):
    """The reading of the Mac in front of the simulators tasks' runs left booted (at most 10 minutes: the plan that keeps them)."""

    def test_the_reading_first_shuts_down_what_waited_ten_minutes(self):
        self.reads(LINE_LIST)
        tools = os.path.dirname(self.script)
        shutil.copy(os.path.join(TOOLS, "mac_quiet.py"), tools)
        write(os.path.join(self.tmp.name, "bin", "top"), "#!/bin/sh\n")
        self.run_ends(OPEN_ID, 9 * 60, *self.IPAD)
        self.run_ends(BUSY_ID, 10 * 60 + 1)
        result = subprocess.run(["python3", "-c", "import sys; sys.path.insert(0, sys.argv[1]); import mac_quiet; mac_quiet.reading()",
                                 tools], env=self.env, capture_output=True, text=True, timeout=60)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(self.shutdowns(), [BUSY_UDID])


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
        # The seconds are open: the script reads the real clock, and a look at a loaded Mac can take one or more.
        self.assertRegex(self.speed_row(CPU_TAKEN), r"^speed: the Mac was still busy after \d+ s: CPU 2% idle, under 50%; "
                                                    r"speed-tabs: the Mac was still busy after \d+ s: CPU 2% idle, under 50%$")

    def test_a_speed_measured_on_a_quiet_mac_says_nothing_of_load(self):
        self.assertEqual(self.speed_row(QUIET), "")


if __name__ == "__main__":
    unittest.main()
