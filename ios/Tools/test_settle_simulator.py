#!/usr/bin/env python3
"""Tests for settle_simulator.py: how long the nightly speed stage waits before it measures on a clone.

Intent (the nightly speed stage measures a clone only once its own first-boot work is done, issue #837): on 27 November 2026 the
nightly run's Library first open at 2,000 songs read 0.581 s against a baseline of 0.263 s and failed the stage. It was the first test
on a clone that had never been booted, measured while the clone's own system processes still used 5 to 8 of the Mac's 10 cores indexing
its system apps; the same test reads 0.21 to 0.25 s on a quiet clone. The stage now waits until the clone's processes have used less
than half of one core over 30 s, and measures anyway after 15 minutes so a clone that never quiets cannot hold the night. A reading
counts from when ps answers it: while a clone boots, ps can take over a minute, and the first version of this wait, which dated a
reading when it asked, called a clone settled at 39% of a core while it was using 570%.

The readings below are real `ps -axww -o pid=,ppid=,time=,args=` output of a 10-core Mac on 27 November 2026, cut to a few processes:
each simulator's launchd_sim and the processes under it that did most of the work, each child's command cut to its program, and two of
the Mac's own processes. The home folder reads /Users/me, and the times between readings are to the second. Each test runs settle()
with a clock of its own, so nothing waits.
Run with: python3 ios/Tools/test_settle_simulator.py
"""

import os
import sys
import unittest
from unittest import mock

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import settle_simulator

RUNTIME = ("/private/var/run/com.apple.security.cryptexd/mnt/com.apple.iPhoneOS.SimulatorRuntime-v24.2.8117.0.6sFEu8/Library/Developer"
           "/CoreSimulator/Profiles/Runtimes/iOS 27.2.simruntime/Contents/Resources/RuntimeRoot")


def launchd_sim(udid):
    return f"launchd_sim /Users/me/Library/Developer/CoreSimulator/Devices/{udid}/data/var/run/launchd_bootstrap.plist"


# Each row is a process: its pid, its parent's, its CPU time (ps's TIME column) at each reading, "" where it was not running, and its
# command.

# Eight readings 30 s apart of the Release clone of a nightly speed stage, from its first boot to the 30 s before its tests started.
NEW_CLONE = "49163EF8-34DA-4346-816B-D8E9AB194FFC"
FIRST_BOOT = [
    (1, 0, ("31:52.42", "31:52.62", "31:52.80", "31:53.02", "31:53.23", "31:53.43", "31:53.55", "31:53.87"), "/sbin/launchd"),
    (173, 1, ("75:21.02", "75:24.72", "75:28.26", "75:31.99", "75:36.01", "75:40.22", "75:44.61", "75:48.40"),
     "/System/Library/PrivateFrameworks/SkyLight.framework/Resources/WindowServer -daemon"),
    (50526, 1, ("0:01.22", "0:04.53", "0:07.55", "0:10.00", "0:13.40", "0:17.16", "0:18.32", "0:18.61"), launchd_sim(NEW_CLONE)),
    (50532, 50526, ("0:09.09", "0:11.26", "0:18.12", "0:19.85", "0:23.56", "0:24.65", "0:24.92", "0:25.10"),
     f"{RUNTIME}/System/Library/CoreServices/SpringBoard.app/SpringBoard"),
    (50573, 50526, ("0:03.38", "0:12.15", "0:22.15", "0:33.44", "0:47.32", "1:00.54", "1:11.15", "1:11.45"), f"{RUNTIME}/usr/libexec/diagnosticd"),
    (50578, 50526, ("0:00.55", "0:00.70", "0:02.51", "0:04.98", "0:06.86", "0:10.30", "0:12.01", "0:12.02"), f"{RUNTIME}/usr/libexec/nsurlsessiond"),
    (50612, 50526, ("0:01.60", "0:05.00", "0:09.72", "0:13.53", "0:14.95", "0:16.79", "0:19.47", "0:19.48"), f"{RUNTIME}/usr/libexec/mobileassetd"),
    (50648, 50526, ("0:00.55", "0:07.31", "0:12.54", "0:13.28", "0:13.36", "0:13.48", "0:13.48", "0:13.48"),
     f"{RUNTIME}/System/Library/PrivateFrameworks/IntelligencePlatformCore.framework/intelligenceplatformd"),
    (50665, 50526, ("0:00.04", "0:02.74", "0:04.51", "0:04.64", "0:06.01", "0:17.06", "0:25.56", "0:25.57"),
     f"{RUNTIME}/System/Library/PrivateFrameworks/AppleMediaServicesUI.framework/amsengagementd"),
    (50667, 50526, ("0:00.39", "0:05.90", "0:13.28", "0:15.73", "0:20.27", "0:20.66", "0:20.66", "0:20.66"),
     f"{RUNTIME}/Applications/PosterBoard.app/PosterBoard"),
    (50921, 50526, ("", "", "0:17.17", "0:53.63", "1:00.81", "1:01.01", "1:05.21", "1:05.21"),
     f"{RUNTIME}/System/Library/PrivateFrameworks/StreamingExtractor.framework/XPCServices/STExtractionService.xpc/STExtractionService"),
    (51155, 50526, ("", "", "", "0:02.33", "0:09.67", "0:09.98", "0:12.05", "0:12.05"), f"{RUNTIME}/Applications/News.app/PlugIns/NewsToday2.appex/NewsToday2"),
    (51406, 50526, ("", "", "", "", "", "0:03.85", "0:10.39", "0:10.39"),
     f"{RUNTIME}/Applications/Health.app/PlugIns/HealthBalanceWidgetExtension.appex/HealthBalanceWidgetExtension"),
    (51409, 50526, ("", "", "", "", "", "0:10.63", "0:14.51", "0:14.51"),
     f"{RUNTIME}/Applications/MobileCal.app/PlugIns/CalendarWidgetExtension.appex/CalendarWidgetExtension"),
    (51422, 50526, ("", "", "", "", "", "0:09.53", "0:11.18", "0:11.18"), f"{RUNTIME}/Applications/Fitness.app/PlugIns/FitnessWidget.appex/FitnessWidget"),
    (51427, 50526, ("", "", "", "", "", "0:18.66", "", ""),
     f"{RUNTIME}/System/Library/PrivateFrameworks/WorkflowKit.framework/XPCServices/BackgroundShortcutRunner.xpc/BackgroundShortcutRunner"),
]

# Two readings 30 s apart of three simulators booted at once: one of a gate run, long settled; a new clone about 100 s into its first
# boot; and a second new clone, about a minute into its own.
SETTLED = "24E8DE0E-B471-494F-B15B-FBFBDF2BA606"
BOOTING = "F7F36397-96C2-49E2-8C51-4DBCC692C6ED"
JUST_BOOTED = "E76ED8B4-F970-423A-B603-19BFD7040C8F"
THREE_SIMULATORS = [
    (1, 0, ("31:29.85", "31:30.09"), "/sbin/launchd"),
    (173, 1, ("70:00.72", "70:04.21"), "/System/Library/PrivateFrameworks/SkyLight.framework/Resources/WindowServer -daemon"),
    (58990, 1, ("0:21.23", "0:21.26"), launchd_sim(SETTLED)),
    (19825, 58990, ("0:00.05", "0:00.14"), f"{RUNTIME}/System/Library/PrivateFrameworks/PairedSync.framework/Support/pairedsyncd"),
    (58993, 58990, ("1:05.76", "1:05.93"), f"{RUNTIME}/System/Library/CoreServices/SpringBoard.app/SpringBoard"),
    (59019, 58990, ("0:11.45", "0:11.51"), f"{RUNTIME}/usr/libexec/dasd"),
    (59034, 58990, ("1:06.59", "1:06.73"), f"{RUNTIME}/usr/libexec/diagnosticd"),
    (59036, 58990, ("0:11.96", "0:12.46"), f"{RUNTIME}/usr/sbin/cfprefsd daemon"),
    (59136, 58990, ("0:07.68", "0:07.95"), f"{RUNTIME}/System/Library/PrivateFrameworks/Search.framework/searchd"),
    (59193, 58990, ("0:10.43", "0:10.79"), f"{RUNTIME}/usr/libexec/spotlightknowledged.updater -u"),
    (18363, 1, ("0:12.24", "0:12.94"), launchd_sim(BOOTING)),
    (20940, 18363, ("0:02.96", "0:05.01"), f"{RUNTIME}/Applications/Fitness.app/PlugIns/MirroredWidgetExtension.appex/MirroredWidgetExtension"),
    (20984, 18363, ("0:01.41", "0:03.92"),
     f"{RUNTIME}/Applications/Health.app/PlugIns/HealthCycleTrackingWidgetExtension.appex/HealthCycleTrackingWidgetExtension"),
    (21026, 18363, ("", "0:03.68"),
     f"{RUNTIME}/Applications/BarcodeScanner.app/PlugIns/BarcodeScannerWidgetExtension.appex/BarcodeScannerWidgetExtension"),
    (21029, 18363, ("", "0:03.93"),
     f"{RUNTIME}/Applications/Passbook.app/PlugIns/PassbookWidgetsExtension-iPhone.appex/PassbookWidgetsExtension-iPhone"),
    (21046, 18363, ("", "0:04.70"), f"{RUNTIME}/Applications/SleepWidgetContainer.app/PlugIns/SleepWidgetExtension.appex/SleepWidgetExtension"),
    (20053, 1, ("0:06.32", "0:08.89"), launchd_sim(JUST_BOOTED)),
    (20911, 20053, ("0:03.28", "0:28.75"),
     f"{RUNTIME}/System/Library/PrivateFrameworks/StreamingExtractor.framework/XPCServices/STExtractionService.xpc/STExtractionService"),
]

# Five readings of the Debug clone of a nightly speed stage just after it booted: ps took 86 s to answer the first, the others under a
# second. They were asked for 0, 87, 97, 107 and 117 s after the first.
BOOTING_SLOWLY = "4B43D9D1-2446-4E78-85B2-ABE0D07946FB"
SLOW_FIRST_READING = [
    (1, 0, ("31:48.30", "31:48.31", "31:48.51", "31:48.66", "31:48.68"), "/sbin/launchd"),
    (173, 1, ("74:15.28", "74:15.31", "74:16.61", "74:17.87", "74:19.13"),
     "/System/Library/PrivateFrameworks/SkyLight.framework/Resources/WindowServer -daemon"),
    (46907, 1, ("0:08.20", "0:08.20", "0:08.98", "0:10.37", "0:11.32"), launchd_sim(BOOTING_SLOWLY)),
    (46990, 46907, ("0:27.95", "0:27.99", "0:31.09", "0:33.75", "0:35.94"), f"{RUNTIME}/usr/libexec/diagnosticd"),
    (47611, 46907, ("", "", "0:04.41", "0:06.42", "0:07.01"),
     f"{RUNTIME}/Applications/KaleidoscopePosterApp.app/Extensions/KaleidoscopePoster.appex/KaleidoscopePoster"),
    (47649, 46907, ("", "", "0:02.79", "0:05.83", "0:06.45"),
     f"{RUNTIME}/Applications/KaleidoscopePosterApp.app/Extensions/KaleidoscopePoster.appex/KaleidoscopePoster"),
    (47655, 46907, ("", "", "0:01.61", "0:06.01", "0:06.02"), f"{RUNTIME}/Applications/UnityPosterApp.app/Extensions/RhizomePoster.appex/RhizomePoster"),
    (47681, 46907, ("", "", "", "0:05.66", "0:05.74"), f"{RUNTIME}/Applications/UnityPosterApp.app/Extensions/RhizomePoster.appex/RhizomePoster"),
    (47781, 46907, ("", "", "", "0:03.86", "0:05.80"), f"{RUNTIME}/Applications/WeatherPosterApp.app/Extensions/WeatherPoster.appex/WeatherPoster"),
    (47795, 46907, ("", "", "", "0:02.59", "0:05.26"), f"{RUNTIME}/Applications/UnityPosterApp.app/Extensions/Unity2025Poster.appex/Unity2025Poster"),
    (47798, 46907, ("", "", "", "0:01.93", "0:05.10"), f"{RUNTIME}/Applications/UnityPosterApp.app/Extensions/Unity2025Poster.appex/Unity2025Poster"),
]


def reading(rows, k):
    """The k-th reading as ps prints it."""
    return "".join(f"{pid:5d} {ppid:5d} {times[k]:>9} {args}\n" for pid, ppid, times, args in rows if times[k])


class Clock:
    """Time that moves only when settle() sleeps or ps answers."""

    def __init__(self):
        self.now = 0

    def __call__(self):
        return self.now

    def sleep(self, seconds):
        self.now += seconds


class Settle(unittest.TestCase):
    def settle(self, udid, rows, asked, took=None):
        """settle() on readings asked for at the seconds in `asked`, ps taking took[k] seconds to answer reading k (no time when not
        given). Each read returns the newest reading asked for by then. A read once the next reading would have been due fails the
        test, since the readings say nothing of what came after."""
        clock = Clock()
        due = asked[-1] + asked[-1] - asked[-2]

        def read():
            if clock.now >= due:
                self.fail(f"settle() was still reading {clock.now} s in, after the last reading")
            k = max(i for i, a in enumerate(asked) if a <= clock.now)
            clock.now += (took or {}).get(k, 0)
            return reading(rows, k)

        return settle_simulator.settle(udid, read, clock, clock.sleep)

    def test_it_waits_out_a_new_clones_first_boot_and_settles_at_its_first_quiet_30_s(self):
        # Every window up to the seventh is over half a core; the seventh used 0.29 + 0.18 + 0.30 + 0.01 + 0.01 + 0.01 = 0.80 s.
        settled, waited, percent = self.settle(NEW_CLONE, FIRST_BOOT, [0, 30, 60, 90, 120, 150, 180, 210])
        self.assertTrue(settled)
        self.assertEqual(waited, 210)
        self.assertAlmostEqual(percent, 80 / 30, places=6)

    def test_a_quiet_simulator_settles_whatever_the_simulators_beside_it_do(self):
        # Its processes used 0.09 + 0.03 + 0.17 + 0.06 + 0.14 + 0.50 + 0.27 + 0.36 = 1.62 s in 30 s, 5.4% of a core, while the new
        # clones beside it used 17.57 s and 28.04 s.
        settled, waited, percent = self.settle(SETTLED, THREE_SIMULATORS, [0, 30])
        self.assertTrue(settled)
        self.assertEqual(waited, 30)
        self.assertAlmostEqual(percent, 5.4, places=6)

    def test_a_simulator_that_stays_busy_is_measured_anyway_once_the_limit_has_passed(self):
        # 0.70 + 2.05 + 2.51 + 3.68 + 3.93 + 4.70 = 17.57 s in 30 s, 58.6% of a core: still busy when the limit, here 30 s, has passed.
        with mock.patch.object(settle_simulator, "LIMIT", 30):
            settled, waited, percent = self.settle(BOOTING, THREE_SIMULATORS, [0, 30])
        self.assertFalse(settled)
        self.assertEqual(waited, 30)
        self.assertAlmostEqual(percent, 1757 / 30, places=6)

    def test_a_reading_ps_took_a_minute_to_answer_does_not_end_a_window(self):
        # The first reading's numbers are of 86 s in, so a window from it to the next reading holds 0.04 s of work, not 91 s of it. The
        # window that counts starts when the first answered and ends 30 s later at the fourth reading, 40.27 s (134%); the next, from
        # the second reading to the fifth, used 3.12 + 7.95 + 7.01 + 6.45 + 6.02 + 5.74 + 5.80 + 5.26 + 5.10 = 52.45 s (175%), and
        # then the limit, here 120 s, has passed.
        with mock.patch.object(settle_simulator, "LIMIT", 120):
            settled, waited, percent = self.settle(BOOTING_SLOWLY, SLOW_FIRST_READING, [0, 87, 97, 107, 117], took={0: 86})
        self.assertFalse(settled)
        self.assertEqual(waited, 121)
        self.assertAlmostEqual(percent, 5245 / 30, places=6)


if __name__ == "__main__":
    unittest.main()
