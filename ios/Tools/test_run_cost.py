#!/usr/bin/env python3
"""Checks run_cost.py, which says what an iOS run costs: it must put every process of a simulator under that simulator,
count the Mac's build tools and what they start, count only the processor time used between readings, and add up
footprints rather than resident sizes (PL-56's ask for a sampler the next iOS app can size its runs with).

The readings are lines of ps and top taken on a Mac with a booted simulator while two builds ran, with the user's folder
renamed to /Users/dev and long command lines cut.
Run with: python3 ios/Tools/test_run_cost.py"""
import os
import sys
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import run_cost

RUNTIME = ("/private/var/run/com.apple.security.cryptexd/mnt/com.apple.iPhoneOS.SimulatorRuntime-v24.3.64.0.6rIKzp"
           "/Library/Developer/CoreSimulator/Profiles/Runtimes/iOS 27.3.simruntime/Contents/Resources/RuntimeRoot")
TOOLCHAIN = "/Applications/Xcode.app/Contents/Developer/Toolchains/XcodeDefault.xctoolchain/usr/bin"
RENDER = ("/Library/Developer/PrivateFrameworks/CoreSimulator.framework/Versions/A/Resources/SimRenderingServices"
          ".simdeviceio/Contents/XPCServices/SimRenderServer.xpc/Contents/MacOS/SimRenderServer")
HUB = "/Applications/Xcode.app/Contents/SharedFrameworks/DVTInstrumentsFoundation.framework/Resources/DTServiceHub"
XCODEBUILD = "/Applications/Xcode.app/Contents/Developer/usr/bin/xcodebuild"
SIMULATOR = "1F2384B0-EDDC-4F31-A084-D21D02FEC304"

NAMES = f"""
    1 /sbin/launchd
 3269 /etc/profiles/per-user/dev/bin/python3
 3335 {TOOLCHAIN}/swift-build
76132 {RENDER}
76164 launchd_sim
76181 {RUNTIME}/System/Library/CoreServices/SpringBoard.app/SpringBoard
93396 {XCODEBUILD}
93607 {HUB}
"""


def table(python, swift, xcodebuild):
    return f"""
    1     0  13:46.75 /sbin/launchd
 3269  3254   {python} /etc/profiles/per-user/dev/bin/python3 ios/Tools/run_cost.py -- swift build
 3335  3269   {swift} {TOOLCHAIN}/swift-build --build-tests --package-path ios/Packages/Domain
76132     1   0:01.15 {RENDER}
76164     1   0:05.71 launchd_sim /Users/dev/Library/Developer/CoreSimulator/Devices/{SIMULATOR}/data/var/run/launchd_bootstrap.plist
76181 76164   0:08.38 {RUNTIME}/System/Library/CoreServices/SpringBoard.app/SpringBoard
93396 45568   {xcodebuild} {XCODEBUILD} -project ios/PraiseLineup.xcodeproj -scheme PraiseLineup
93607 93396   0:00.15 {HUB}
"""


FIRST = table("0:00.06", "0:02.19", "1:07.36")
SECOND = table("0:00.07", "0:02.23", "1:07.40")
TOP = """PID    MEM
93607  3840K
93396  189M
76181  67M
76164  17M
76132  118M
1      34M
"""


class RunCostTests(unittest.TestCase):
    def test_processes_are_grouped_by_what_started_them(self):
        groups = run_cost.classify(run_cost.parse(FIRST, NAMES))
        self.assertEqual(groups, {
            1: "other", 3269: "other", 3335: "build", 93396: "build", 93607: "build",
            76132: "simhost", 76164: "sim:" + SIMULATOR, 76181: "sim:" + SIMULATOR})

    def test_a_build_tool_inside_a_simulator_belongs_to_the_simulator(self):
        processes = run_cost.parse(FIRST, NAMES.replace(f"{RUNTIME}/System/Library/CoreServices/SpringBoard.app/SpringBoard",
                                                        f"{RUNTIME}/usr/bin/xctest"))
        self.assertEqual(run_cost.classify(processes)[76181], "sim:" + SIMULATOR)

    def test_the_hosts_of_a_run_with_no_simulator_are_one_group(self):
        slots = "/Users/dev/Library/Caches/simless/slots/com.rojcarranza.praiselineup"
        app = "Native/PraiseLineup.app/PraiseLineup"
        table = f"""
82267 1 0:03.10 {slots}.simless1/{app} --simless-port 58551 --simless-idle 1800
82301 1 1:12.40 {slots}.simless1-test/{app}
82302 1 0:58.02 {slots}.simless1-test2/{app}
"""
        names = "\n".join(f"{pid} {slots}.{slot}/{app}" for pid, slot in ((82267, "simless1"), (82301, "simless1-test"), (82302, "simless1-test2")))
        self.assertEqual(set(run_cost.classify(run_cost.parse(table, names)).values()), {"simless:simless1"})

    def test_match_sets_apart_builds_that_do_not_name_the_path(self):
        groups = run_cost.classify(run_cost.parse(FIRST, NAMES), "ios/Packages/Domain")
        self.assertEqual((groups[3335], groups[93396], groups[93607]), ("build", "otherbuild", "otherbuild"))

    def test_only_time_used_between_readings_and_footprints_are_added_up(self):
        totals = run_cost.Totals(cores=12)
        memory = run_cost.parse_memory(TOP)
        totals.add(100.0, run_cost.parse(FIRST, NAMES), memory)
        reading = totals.add(102.0, run_cost.parse(SECOND, NAMES), memory)
        # swift-build and xcodebuild used 0.04 s each; the 67 s xcodebuild had used before is not this run's.
        seconds, mib, count = reading["build"]
        self.assertAlmostEqual(seconds, 0.08)
        self.assertEqual((mib, count), (189 + 3.75, 3))
        self.assertEqual(reading["sim:" + SIMULATOR], [0.0, 84.0, 2])
        self.assertAlmostEqual(totals.groups["build"]["cores"], 0.04)

    def test_a_process_started_between_readings_counts_and_a_missed_old_one_does_not(self):
        without = "\n".join(line for line in FIRST.splitlines() if not line.startswith((" 3335", "93396")))
        totals = run_cost.Totals(cores=12)
        totals.add(100.0, run_cost.parse(without, NAMES), {})
        reading = totals.add(102.0, run_cost.parse(SECOND, NAMES), {})
        # 2.23 s fits in two seconds on 12 cores, so swift-build is new; 67.4 s does not, so xcodebuild was only missed.
        self.assertAlmostEqual(reading["build"][0], 2.23)

    def test_processor_times_with_days_and_hours(self):
        self.assertAlmostEqual(run_cost.cpu_seconds("13:46.75"), 826.75)
        self.assertAlmostEqual(run_cost.cpu_seconds("1-02:00:01.50"), 93601.5)


if __name__ == "__main__":
    unittest.main()
