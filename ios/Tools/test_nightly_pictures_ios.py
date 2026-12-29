#!/usr/bin/env python3
"""Tests for the iOS version the full run's iPhone UI stage runs on (pictures_runtime.sh and nightly_ui_tests.sh).

Intent (issue #1446): the approved pictures are for the one iOS version ios/ShotBaselines/ios-version names, and the stage that compares
them ran on the lowest one the Mac had, so on a Mac that also had iOS 27.2 every picture test refused, hours into the run. So that
stage runs on the named version and the other stages keep the gate's simulator; a Mac without the version is told so before anything is
built, with how to install it, and no result is written, so the commit can still be run once it is there.

Everything runs in scratch folders with stand-ins and no simulator. Run with: python3 ios/Tools/test_nightly_pictures_ios.py
"""

import json
import os
import subprocess
import unittest

import test_nightly_stop as stop
import test_task_simulator as sims

# The third runtime of a Mac that lists iOS 27.2, the iPhone Duo's own iOS 27.2 and iOS 27.3, read with Xcode 27.3.
IOS_27_3 = sims.runtime("iOS-27-3", "27.3", "24C64", sims.IPHONE_18_PRO)
WITH_27_3 = [sims.IOS_27_2_DUO, sims.IOS_27_2, IOS_27_3]
WITHOUT_27_3 = [sims.IOS_27_2_DUO, sims.IOS_27_2]
RUNTIME = "com.apple.CoreSimulator.SimRuntime."
INSTALL = "xcodebuild -downloadPlatform iOS -buildVersion 27.3"

# test_nightly_stop's simctl, which has no create and no runtimes. create and clone note what they made from what.
XCRUN = """#!/bin/sh
case "$1 $2 $3" in
  "simctl list devicetypes") echo "iPhone 18 Pro (com.apple.CoreSimulator.SimDeviceType.iPhone-18-Pro)"; exit 0 ;;
  "simctl list -j") [ "$4" = runtimes ] && { cat "$PL_RUNTIMES"; exit 0; } ;;
  "simctl create "*)
    id=$(uuidgen); echo "    $3 ($id) (Shutdown) " >> "$PL_DEVICES"
    echo "created $3 on ${5:-the newest runtime}" >> "$PL_MARKS"; echo "$id"; exit 0 ;;
  "simctl clone "*)
    base=$(sed -n "s/^ *\\(.*\\) ($3) .*/\\1/p" "$PL_DEVICES")
    id=$("$(dirname "$0")/xcrun-devices" "$@"); echo "cloned $id from $base" >> "$PL_MARKS"; echo "$id"; exit 0 ;;
esac
if [ "$1" = xcresulttool ]; then
  p=""; prev=""
  for a; do [ "$prev" = --path ] && p=$a; prev=$a; done
  [ -e "$p" ] || exit 1
fi
exec "$(dirname "$0")/xcrun-devices" "$@"
"""


def source(name):
    return stop.read(os.path.join(stop.TOOLS, name))


class PicturesRuntime(sims.ScratchSimulators):
    """What pictures_runtime.sh prints for a checkout."""

    def pictures_runtime(self, version="27.3\n"):
        checkout = os.path.join(self.tmp.name, "checkout")
        os.makedirs(os.path.join(checkout, "ios", "ShotBaselines"))
        if version is not None:
            with open(os.path.join(checkout, "ios", "ShotBaselines", "ios-version"), "w") as f:
                f.write(version)
        done = subprocess.run(["sh", os.path.join(stop.TOOLS, "pictures_runtime.sh"), checkout], env=self.env,
                              capture_output=True, text=True, timeout=60)
        return done.returncode, done.stdout.strip(), done.stderr

    def test_the_named_version_is_picked_though_an_older_one_is_installed(self):
        self.has_runtimes(WITH_27_3)
        self.assertEqual(self.pictures_runtime()[:2], (0, RUNTIME + "iOS-27-3"))

    def test_the_iphone_duos_own_runtime_of_that_version_is_not_picked(self):
        self.has_runtimes(WITH_27_3)
        self.assertEqual(self.pictures_runtime("27.2\n")[:2], (0, RUNTIME + "iOS-27-2"))

    def test_a_mac_without_the_version_is_told_which_and_how_to_install_it(self):
        self.has_runtimes(WITHOUT_27_3)
        status, printed, said = self.pictures_runtime()
        self.assertEqual((status, printed), (1, ""))
        self.assertIn("no simulator runtime of that version", said)
        self.assertIn(INSTALL, said)

    def test_a_simctl_that_does_not_answer_is_not_told_as_a_missing_version(self):
        stop.write(os.path.join(self.tmp.name, "bin", "xcrun"), "#!/bin/sh\necho 'CoreSimulatorService connection became invalid.' >&2\nexit 1\n")
        status, printed, said = self.pictures_runtime()
        self.assertEqual((status, printed), (1, ""))
        self.assertIn("could not be read", said)
        self.assertNotIn("Install it", said)

    def test_a_checkout_from_before_the_file_names_no_runtime(self):
        self.assertEqual(self.pictures_runtime(None), (0, "", ""))


class FullRunOnThePicturesVersion(stop.ScratchCheckouts):
    only = "live phones"
    xcodebuild = stop.STAGE_XCODEBUILD
    xcrun = XCRUN
    app_files = {"ios/Tools/with_local_server.sh": stop.LOCAL_SERVER, "ios/Tools/task_simulator.sh": source("task_simulator.sh"),
                 "ios/Tools/one_place_per_task.sh": source("one_place_per_task.sh"),
                 "ios/Tools/simulator_line.sh": source("simulator_line.sh"),
                 "ios/Tools/unused_simulators.sh": source("unused_simulators.sh"),
                 "ios/Tools/slim_simulators.sh": source("slim_simulators.sh"),
                 "ios/Tools/build_in_checkout.sh": source("build_in_checkout.sh"), "ios/ShotBaselines/ios-version": "27.3\n"}

    def on_a_mac_with(self, runtimes):
        self.env["PL_RUNTIMES"] = os.path.join(self.tmp.name, "runtimes.json")
        with open(self.env["PL_RUNTIMES"], "w") as f:
            json.dump({"runtimes": runtimes}, f)

    def test_the_iphone_ui_stage_runs_on_the_version_and_the_other_stages_keep_theirs(self):
        self.on_a_mac_with(WITH_27_3)
        status, out = self.finish(self.start(self.env))
        self.assertEqual(status, 0, out)
        marks = self.marks_seen()
        self.assertIn(f"created PL-nightly base iOS-27-3 iPhone 18 Pro on {RUNTIME}iOS-27-3", marks, out)
        bases = [m.split(" ", 3) for m in marks if m.startswith("cloned ")]    # cloned <id> from <base>
        self.assertEqual([b[3] for b in bases], ["PL-gate iPhone 18 Pro", "PL-gate iPhone 18 Pro",    # the build, the live sync tests
                                                 "PL-nightly base iOS-27-3 iPhone 18 Pro"], out)
        [args] = [m for m in marks if m.startswith("ui-iphone args: ")]
        self.assertIn(f"-destination platform=iOS Simulator,id={bases[2][1]} ", args)

    def test_a_full_run_on_a_mac_without_the_version_says_so_before_it_builds_and_writes_no_result(self):
        self.on_a_mac_with(WITHOUT_27_3)
        done = subprocess.run(["/bin/sh", os.path.join(self.app, "ios/Tools/nightly_ui_tests.sh")], env=self.env,
                              capture_output=True, text=True, timeout=120)
        self.assertEqual(done.returncode, 4, done.stderr)
        self.assertIn("The approved pictures are for iOS 27.3", done.stderr)
        self.assertIn(INSTALL, done.stderr)
        self.assertEqual(self.marks_seen(), [], "the run built, made a simulator or posted something")
        self.assertEqual(os.listdir(self.home), ["runs"], "a checkout or the lock is still in the nightly folder")
        self.assertEqual(os.listdir(os.path.join(self.home, "runs")), [], "the refused run left a folder, whose result would skip the next run")

    def test_a_run_without_that_stage_does_not_need_the_version(self):
        self.on_a_mac_with(WITHOUT_27_3)
        self.only = "live"
        status, out = self.finish(self.start(self.env))
        self.assertEqual([r[:2] for r in self.stages()], [["Live sync tests, iPhone 18 Pro", "passed"]], out)
        self.assertEqual(status, 0, out)


if __name__ == "__main__":
    unittest.main()
