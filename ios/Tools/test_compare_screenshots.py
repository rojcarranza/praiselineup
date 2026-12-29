#!/usr/bin/env python3
"""Tests for compare_screenshots.sh --two: the light looks and the dark looks of the picture check on two simulators at once.

Intent (the ask that split the check by look): "run two looks at a time on two simulators, inside the limit of two task simulators
per Mac", with "every state is still compared in every look". The script runs the real task_simulator.sh with the stand-ins of
simulator_stand_ins.py, one for xcodebuild and one for infinitary-load-axi, so nothing is built and no simulator is touched.
Run with: python3 ios/Tools/test_compare_screenshots.py
"""

import itertools
import os
import shutil
import signal
import subprocess
import time
import unittest

import test_task_simulator as sims

HARNESSES = ("ChartStateScreenshots", "SundayStageScreenshots", "TeamToolsScreenshots", "EditorScreenshots")
# The four looks the approved pictures hold, as the harnesses' test names.
LIGHT = ("testLightDefault", "testLightLargest")
DARK = ("testDarkDefault", "testDarkLargest")
SECOND_UDID = "4E0B7C21-9A8D-4F3E-B1C2-5D6E7F8A9B0C"
OTHER_UDID = sims.BUSY_UDID

# Notes its arguments, then does what $PL_HALF says for a test run: "fail:<test>" fails the run that was asked for that test;
# "stay" writes the run's process id and goes on until stopped;
# "meet" ends well only when the other run started while this one ran; "alone" fails when the other run is running.
XCODEBUILD = """#!/bin/sh
echo "xcodebuild $*" >> "$PL_MARKS"
case "$*" in *test-without-building*) ;; *) exit 0 ;; esac
half=light
case "$*" in */testDarkDefault*) half=dark ;; esac
other=dark
[ "$half" = light ] || other=light
case "$PL_HALF" in
  fail:*) case "$*" in *"/${PL_HALF#fail:}"*) echo "error: a picture no longer matches"; exit 65 ;; esac ;;
  stay)
    echo $$ > "$PL_MARKS.$half"
    exec sleep 60 ;;
  meet)
    : > "$PL_MARKS.$half"
    for _ in $(seq 100); do [ -e "$PL_MARKS.$other" ] && exit 0; sleep 0.1; done
    exit 1 ;;
  alone)
    mkdir "$PL_MARKS.running" || exit 1
    sleep 1
    rmdir "$PL_MARKS.running" ;;
esac
exit 0
"""

LOAD_LINE = """#!/bin/sh
# Stands in for infinitary-load-axi run: notes the declared sizes, then runs the program at once.
echo "line $2 $3 $4 $5" >> "$PL_MARKS"
shift 6
exec "$@"
"""


class TwoSimulators(sims.ScratchSimulators):
    def setUp(self):
        super().setUp()
        bins = self.env["PATH"].split(os.pathsep)[0]
        for name, text in (("xcodebuild", XCODEBUILD), ("infinitary-load-axi", LOAD_LINE)):
            with open(os.path.join(bins, name), "w") as f:
                f.write(text)
            os.chmod(os.path.join(bins, name), 0o755)
        # A working copy named by the task's id, as Infinitary's are.
        tools = os.path.join(self.tmp.name, sims.TASK, "ios", "Tools")
        self.copy_scripts(tools)
        shutil.copy(os.path.join(sims.TOOLS, "compare_screenshots.sh"), tools)
        self.script = os.path.join(tools, "compare_screenshots.sh")
        self.mac()

    def mac(self, others=0):
        """This task's two stock simulators, shut down, with this many other tasks' simulators running."""
        text = f"""== Devices ==
-- iOS 27.0 --
    {sims.NAME} stock ({sims.UDID}) (Shutdown)
    {sims.NAME} stock 2 ({SECOND_UDID}) (Shutdown)
"""
        if others:
            text += f"    PL-{sims.BUSY_ID} iPhone 18 Pro ({OTHER_UDID}) (Booted)\n"
        self.reads(text)
        open(self.marks, "w").close()

    def compare(self, mode, *harnesses):
        return subprocess.run(["sh", self.script, mode, "--two", *harnesses], env=self.env, capture_output=True, text=True, timeout=60)

    def builds(self):
        return [line for line in self.changes().splitlines() if line.startswith("xcodebuild ")]

    def test_two_runs_take_every_harness_asked_for_in_each_look_exactly_once(self):
        subsets = [chosen for size in range(1, 5) for chosen in itertools.combinations(HARNESSES, size)]
        for mode, harnesses in itertools.product(("check", "record"), subsets):
            with self.subTest(mode=mode, harnesses=harnesses):
                self.mac()
                result = self.compare(mode, *harnesses)
                self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
                build, *runs = self.builds()
                self.assertTrue(build.endswith(" build-for-testing"), build)
                self.assertEqual(len(runs), 2)
                asked = [[word.split("PraiseLineupUITests/")[1] for word in run.split() if word.startswith("-only-testing:")] for run in runs]
                self.assertCountEqual(
                    asked[0] + asked[1], [f"{harness}/{look}" for harness in harnesses for look in LIGHT + DARK])
                self.assertCountEqual([{name.split("/")[1] for name in half} for half in asked], [set(LIGHT), set(DARK)])
                destinations = {word for run in runs for word in run.split() if word.startswith("id=") or ",id=" in word}
                self.assertEqual({d.split("id=")[1] for d in destinations}, {sims.UDID, SECOND_UDID})

    def test_the_two_runs_are_on_their_simulators_at_once(self):
        self.env["PL_HALF"] = "meet"
        result = self.compare("check")
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)

    def test_with_one_place_free_the_runs_go_one_after_the_other(self):
        self.env["PL_HALF"] = "alone"
        self.mac(others=1)
        result = self.compare("check")
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertEqual(len(self.builds()), 3)
        self.assertNotIn(f"simctl shutdown {OTHER_UDID}", self.changes())

    def test_a_failure_in_either_run_fails_the_check_and_shows_why(self):
        for test in ("testLightLargest", "testDarkDefault"):
            with self.subTest(test):
                self.env["PL_HALF"] = "fail:" + test
                self.mac()
                result = self.compare("check")
                self.assertEqual(result.returncode, 65, result.stdout + result.stderr)
                self.assertIn("error: a picture no longer matches", result.stdout)
                # The other run still ran to its end.
                self.assertEqual(len(self.builds()), 3)

    def alive(self, pid):
        try:
            os.kill(pid, 0)
        except ProcessLookupError:
            return False
        return True

    def test_a_stopped_script_stops_both_runs_and_has_named_their_logs(self):
        # Ctrl-C signals the whole process group, a plain kill the script alone.
        for name, send, number in (("interrupt", os.killpg, signal.SIGINT), ("kill", os.kill, signal.SIGTERM)):
            with self.subTest(name):
                self.env["PL_HALF"] = "stay"
                self.mac()
                markers = [self.marks + ".light", self.marks + ".dark"]
                for marker in markers:
                    if os.path.exists(marker):
                        os.remove(marker)
                # A test run started in the background inherits an ignored interrupt, which a shell cannot trap.
                script = subprocess.Popen(
                    ["sh", self.script, "check", "--two"], env=self.env, text=True, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL,
                    start_new_session=True, preexec_fn=lambda: signal.signal(signal.SIGINT, signal.SIG_DFL))
                self.addCleanup(script.communicate)
                self.addCleanup(self.kill_group, script.pid)
                named = script.stdout.readline()
                self.assertIn("DerivedData/compare_screenshots/light.log", named)
                self.assertIn("DerivedData/compare_screenshots/dark.log", named)
                runs = [int(self.read_when_written(marker)) for marker in markers]
                send(script.pid, number)
                deadline = time.time() + 20
                while any(self.alive(pid) for pid in runs) and time.time() < deadline:
                    time.sleep(0.1)
                self.assertEqual([pid for pid in runs if self.alive(pid)], [])
                script.wait(timeout=20)
                self.kill_group(script.pid)

    def kill_group(self, pid):
        try:
            os.killpg(pid, signal.SIGKILL)
        except (ProcessLookupError, PermissionError):
            pass

    def read_when_written(self, path):
        deadline = time.time() + 30
        while time.time() < deadline:
            if os.path.exists(path):
                with open(path) as f:
                    text = f.read()
                if text.endswith("\n"):
                    return text
            time.sleep(0.1)
        self.fail(f"{path} was never written")

    def test_each_run_declares_its_size_to_the_line(self):
        result = self.compare("check")
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        declared = sorted(line for line in self.changes().splitlines() if line.startswith("line "))
        # AGENTS.md, "Build and test": a build with -jobs 4, and a run that boots a simulator.
        self.assertEqual(declared, [
            "line --processors 4 --memory-mib 4000", "line --processors 4 --memory-mib 4000", "line --processors 4 --memory-mib 6000"])

    def test_a_simulator_without_every_service_is_refused(self):
        # The owner's plan for slim task simulators: "The approved pictures ... stay stock".
        slim = "7F1B2C3D-4E5F-4A6B-8C7D-9E0F1A2B3C4D"
        gate = "834A1AC5-C8C5-4557-BAE7-C074F6A24F18"
        self.reads(f"""== Devices ==
-- iOS 27.0 --
    {sims.NAME} ({slim}) (Booted)
    {sims.NAME} stock ({sims.UDID}) (Booted)
    {sims.NAME} stock 2 ({SECOND_UDID}) (Booted)
    PL-gate iPhone 18 Pro ({gate}) (Booted)
""")
        for udid, status in ((slim, 2), (sims.UDID, 0), (SECOND_UDID, 0), (gate, 0)):
            with self.subTest(udid=udid):
                open(self.marks, "w").close()
                result = subprocess.run(["sh", self.script, "check", udid], env=self.env, capture_output=True, text=True, timeout=60)
                self.assertEqual(result.returncode, status, result.stderr)
                self.assertEqual(len(self.builds()), 0 if status else 1)


if __name__ == "__main__":
    unittest.main()
