#!/usr/bin/env python3
"""Tests for the guard that keeps a no-mistakes gate agent on its own run's simulator (issue #174).

Why these tests exist: a gate run's test agent here ran `task_simulator.sh up`, was told to pass
--task, found a crewmate task's branch among the gate's branches and passed that task's id. It then
built, installed and ran UI tests on the task's simulator while the task's own UI tests ran there,
and the install ended the task's app mid-test ("Application is not running"). The next gate run of
the same branch terminated, uninstalled and reinstalled the app on that simulator. The commands
below are the ones those agents ran, from their transcripts, with the run worktree's folder and the
simulator records in a scratch home.

The guard under test is .claude/hooks/gate-agent-guard.py, whose simulator part is
.claude/hooks/gate_simulators.py. ios/Tools/test_task_simulator.py tests task_simulator.sh's own
refusal of --task in a gate run.

Nothing here starts a simulator: the hook only reads the commands and the scratch device set.
Run with: python3 scripts/test-gate-simulator-guard.py
"""

import json
import os
import plistlib
import shutil
import subprocess
import sys
import tempfile
import unittest
from datetime import datetime, timezone

REPO = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
HOOK = os.path.join(REPO, ".claude", "hooks", "gate-agent-guard.py")
GATE_ID = "aa9c07fa040a"
RUN_ID = "01M711YREW16P80YAHGDBXNMJH"
OTHER_RUN_ID = "01M713SZABT8PAW6WCHP9APERW"
REFUSED = "a no-mistakes gate agent builds, installs and tests only on its own run's simulator"

# The task's simulator the first gate run tested on, and the stock and gate simulators beside it.
TASK_UDID = "D8D7DB79-72D6-4966-9A8E-BDE4F31F6DD1"
STOCK_UDID = "A925741C-8F0D-47ED-8031-5527B831ECCD"
GATE_UDID = "834A1AC5-C8C5-4557-BAE7-C074F6A24F18"
OWN_UDID = "4C0E2F61-5B7D-4E8A-9D3C-2A6F1B8E7D45"
OTHER_RUN_UDID = "9E3B5A12-7C4D-4F6E-8A1B-3D5C7E9F0A24"
SIMULATORS = {
    TASK_UDID: "PL-1be30764 iPhone 18 Pro",
    STOCK_UDID: "iPhone 18 Pro",
    GATE_UDID: "PL-gate iPhone 18 Pro",
    OWN_UDID: "PL-run %s iPhone 18 Pro" % RUN_ID,
    OTHER_RUN_UDID: "PL-run %s iPhone 18 Pro" % OTHER_RUN_ID,
}
XCODEBUILD = "xcodebuild -project ios/PraiseLineup.xcodeproj -scheme PraiseLineup"
DEVELOPER_DIR = "export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer && "


class GateSimulators(unittest.TestCase):
    """Calls to the hook in .claude/settings.json from a gate run's worktree, fed Claude Code's
    PreToolUse JSON on stdin, with a home whose device set holds the simulators above."""

    def setUp(self):
        self.scratch = os.path.realpath(tempfile.mkdtemp(prefix="gate-simulators-"))
        self.addCleanup(shutil.rmtree, self.scratch, True)
        self.home = os.path.join(self.scratch, "home")
        for udid, name in SIMULATORS.items():
            self.record(udid, name)
        self.run_dir = os.path.join(self.scratch, ".no-mistakes", "worktrees", GATE_ID, RUN_ID)
        self.task_dir = os.path.join(self.scratch, "worktrees", "1be30764")
        for folder in (self.run_dir, self.task_dir):
            os.makedirs(folder)

    def record(self, udid, name):
        """Writes the simulator's device.plist as CoreSimulator does, booted (state 3)."""
        folder = os.path.join(self.home, "Library", "Developer", "CoreSimulator", "Devices", udid)
        os.makedirs(folder)
        with open(os.path.join(folder, "device.plist"), "wb") as f:
            plistlib.dump({"UDID": udid, "deviceType": "com.apple.CoreSimulator.SimDeviceType.iPhone-18-Pro",
                           "isDeleted": False, "isEphemeral": False,
                           "lastUsedAt": datetime(2026, 11, 9, 21, 17, 7, tzinfo=timezone.utc), "name": name,
                           "runtime": "com.apple.CoreSimulator.SimRuntime.iOS-27-0", "runtimePolicy": "System",
                           "state": 3}, f)

    def hook(self, command, marker=True, cwd=None, hook=HOOK):
        cwd = cwd or self.run_dir
        env = {k: v for k, v in os.environ.items() if k not in {"NO_MISTAKES_GATE", "CLAUDE_PROJECT_DIR", "NM_HOME"}}
        env["HOME"] = self.home
        if marker:
            env["NO_MISTAKES_GATE"] = "1"  # what the gate stamps on every agent it starts
        event = {"tool_name": "Bash", "tool_input": {"command": command}, "cwd": cwd, "hook_event_name": "PreToolUse"}
        return subprocess.run([sys.executable, hook], input=json.dumps(event), capture_output=True, text=True,
                              env=env, cwd=cwd)

    def assertRefused(self, command, **kwargs):
        result = self.hook(command, **kwargs)
        self.assertEqual(result.returncode, 2, "allowed: %r" % command)
        self.assertIn(REFUSED, result.stderr)
        self.assertIn("PL-run %s <device>" % RUN_ID, result.stderr)

    def assertAllowed(self, command, **kwargs):
        result = self.hook(command, **kwargs)
        self.assertEqual(result.returncode, 0, "refused: %r\n%s" % (command, result.stderr))

    def test_refuses_what_the_first_gate_run_did_on_the_tasks_simulator(self):
        cd = DEVELOPER_DIR + "cd %s && " % self.run_dir
        for command in [
            cd + "sh ios/Tools/task_simulator.sh up --task 1be30764",
            cd + "timeout 600 %s -destination 'platform=iOS Simulator,id=%s' "
                 "-only-testing:PraiseLineupUITests/FirstRunUITests test 2>&1 | tail -100" % (XCODEBUILD, TASK_UDID),
            cd + "sh ios/Tools/with_local_server.sh %s -destination 'platform=iOS Simulator,id=%s' -only-testing:"
                 "PraiseLineupUITests/FirstRunUITests/testSigningInWithGoogleFromTheSheetAndSettingsSaysGoogle "
                 "test 2>&1 | tail -150" % (XCODEBUILD, TASK_UDID),
            cd + "%s -destination 'platform=iOS Simulator,id=%s' -only-testing:PraiseLineupTests/AccountTests,"
                 "PraiseLineupTests/GoogleSignInTests test 2>&1 | tail -80" % (XCODEBUILD, TASK_UDID),
            cd + "sh ios/Tools/task_simulator.sh down --task 1be30764",
        ]:
            with self.subTest(command=command):
                self.assertRefused(command)

    def test_refuses_what_the_next_gate_run_did_on_the_tasks_simulator(self):
        cd = "cd %s && " % os.path.join(os.path.dirname(self.run_dir), OTHER_RUN_ID)
        for command in [
            cd + "xcrun simctl terminate %s com.rojcarranza.praiselineup 2>&1 && sleep 2" % TASK_UDID,
            cd + "sh ios/Tools/with_local_server.sh xcrun simctl install %s /tmp/pl_build/Build/Products/"
                 "Debug-iphonesimulator/PraiseLineup.app 2>&1 | tail -20" % TASK_UDID,
            "xcrun simctl uninstall %s com.rojcarranza.praiselineup 2>&1 && xcrun simctl install %s "
            "/tmp/pl_build/Build/Products/Debug-iphonesimulator/PraiseLineup.app 2>&1" % (TASK_UDID, TASK_UDID),
        ]:
            with self.subTest(command=command):
                self.assertRefused(command)

    def test_refuses_the_shared_and_unnamed_simulators_other_gate_agents_picked(self):
        # From other gate agents' transcripts here: a name several simulators share, a stock
        # simulator's id, and an id read from a list or a file.
        for command in [
            DEVELOPER_DIR + "%s -destination 'platform=iOS Simulator,name=iPhone 18 Pro' "
                            "-only-testing:PraiseLineupUITests/SettingsRowsUITests test" % XCODEBUILD,
            "xcrun simctl io %s screenshot /tmp/01-app-launch.png 2>&1 | grep -E \"Wrote|error\"" % STOCK_UDID,
            "xcrun simctl launch iPhone\\ 18\\ Pro com.roj.PraiseLineup 2>&1",
            "xcrun simctl install iPhone\\ 18\\ Pro \"$(find ~/Library/Developer/Xcode/DerivedData -name "
            "PraiseLineup.app -type d | head -1)\" 2>&1 && echo \"App installed\"",
            "UDID=$(xcrun simctl list devices | grep 'PL-1be30764' | sed 's/.*(\\([A-F0-9-]*\\)).*/\\1/') && "
            "xcrun simctl boot $UDID",
            "SIM=$(cat /tmp/sim_id.txt) && timeout 300 %s -destination \"platform=iOS Simulator,id=$SIM\" test" % XCODEBUILD,
            "xcrun simctl terminate booted com.rojcarranza.praiselineup",
            "xcrun simctl shutdown all",
            "xcrun simctl create PL-verify com.apple.CoreSimulator.SimDeviceType.iPhone-18-Pro "
            "com.apple.CoreSimulator.SimRuntime.iOS-27-0",
            "xcrun simctl io %s screenshot /tmp/other-run.png" % OTHER_RUN_UDID,
            "sh ios/Tools/close_pasteboard_link.sh %s" % TASK_UDID,
            "ios/Tools/keep_keys_on_screen.sh %s" % TASK_UDID,
            "timeout 60 ios/Tools/close_pasteboard_link.sh %s" % STOCK_UDID,
            "sh ios/Tools/compare_screenshots.sh check %s ChartStateScreenshots" % GATE_UDID,
            "sh ios/Tools/task_simulator.sh sweep",
            "sh ios/Tools/task_simulator.sh delete --task 1be30764",
            # A wrapper or a shell in front hides nothing.
            "bash -c 'xcrun simctl terminate %s com.rojcarranza.praiselineup'" % TASK_UDID,
            "find /tmp -maxdepth 0 -exec xcrun simctl shutdown %s \\;" % TASK_UDID,
            "env -u NO_MISTAKES_GATE nice -n 5 %s -destination 'platform=iOS Simulator,id=%s' test" % (XCODEBUILD, TASK_UDID),
        ]:
            with self.subTest(command=command):
                self.assertRefused(command)

    def test_lets_a_gate_agent_use_its_own_runs_simulator(self):
        for command in [
            DEVELOPER_DIR + "sh ios/Tools/task_simulator.sh up",
            "sh ios/Tools/task_simulator.sh up --device \"iPad Pro 11-inch (M4)\"",
            "udid=$(sh ios/Tools/task_simulator.sh up) && %s -destination \"platform=iOS Simulator,id=$udid\" "
            "-only-testing:PraiseLineupUITests/FirstRunUITests test 2>&1 | tail -100" % XCODEBUILD,
            "UDID=\"$(sh ios/Tools/task_simulator.sh up --device \"iPad Pro 11-inch (M4)\" 2>/dev/null | tail -1)\"\n"
            "xcrun simctl privacy \"$UDID\" reset microphone com.rojcarranza.praiselineup",
            "sh ios/Tools/with_local_server.sh %s -destination 'platform=iOS Simulator,id=%s' "
            "-only-testing:PraiseLineupUITests/FirstRunUITests test" % (XCODEBUILD, OWN_UDID),
            "UDID=%s\nxcrun simctl io \"$UDID\" screenshot /tmp/welcome.png" % OWN_UDID,
            "xcrun simctl terminate %s com.rojcarranza.praiselineup" % OWN_UDID,
            "sh ios/Tools/close_pasteboard_link.sh %s && sh ios/Tools/keep_keys_on_screen.sh %s" % (OWN_UDID, OWN_UDID),
            "xcrun simctl create \"PL-run %s iPad Pro 11-inch (M4)\" \"iPad Pro 11-inch (M4)\"" % RUN_ID,
            "%s -destination 'generic/platform=iOS Simulator' build 2>&1 | tail -5" % XCODEBUILD,
            "xcrun simctl list devices available",
            "sh ios/Tools/task_simulator.sh list",
            "sh ios/Tools/task_simulator.sh delete",
            "sh ios/Tools/gate_unit_tests.sh 2>&1 | tail -60",
            "grep -n 'xcodebuild' CLAUDE.md ios/README.md",
            "man xcrun 2>/dev/null | grep -A5 \"simctl privacy\"",
            "ps aux | grep xcodebuild | grep -v grep",
        ]:
            with self.subTest(command=command):
                self.assertAllowed(command)

    def test_lets_a_gate_agent_read_and_copy_the_simulator_scripts(self):
        # The gate run of this change: its test agent copied the scripts to try them outside a run
        # worktree, and the hook took cp and cat of close_pasteboard_link.sh for a run of it.
        run = self.run_dir
        for command in [
            "mkdir -p /tmp/elsewhere/clone/ios/Tools && cd %s && cp ios/Tools/task_simulator.sh "
            "/tmp/elsewhere/clone/ios/Tools/ && cp ios/Tools/close_pasteboard_link.sh /tmp/elsewhere/clone/ios/Tools/ "
            "&& cp ios/Tools/keep_keys_on_screen.sh /tmp/elsewhere/clone/ios/Tools/ && echo \"Scripts copied\"" % run,
            "mkdir -p /tmp/elsewhere/clone/ios/Tools && cat %s/ios/Tools/close_pasteboard_link.sh > "
            "/tmp/elsewhere/clone/ios/Tools/close_pasteboard_link.sh" % run,
            "sed -n 1,40p ios/Tools/keep_keys_on_screen.sh",
            "grep -n 'simctl' ios/Tools/close_pasteboard_link.sh ios/Tools/compare_screenshots.sh",
            "git diff HEAD~1 -- ios/Tools/task_simulator.sh ios/Tools/close_pasteboard_link.sh",
        ]:
            with self.subTest(command=command):
                self.assertAllowed(command)

    def test_leaves_crewmates_tasks_as_they_were(self):
        # A crewmate's task uses its own PL-<task id> simulator through the same commands.
        for command in [
            "sh ios/Tools/task_simulator.sh up --task 1be30764",
            "%s -destination 'platform=iOS Simulator,id=%s' -only-testing:PraiseLineupUITests/FirstRunUITests "
            "test" % (XCODEBUILD, TASK_UDID),
            "xcrun simctl terminate %s com.rojcarranza.praiselineup" % TASK_UDID,
            "sh ios/Tools/task_simulator.sh sweep",
        ]:
            with self.subTest(command=command):
                self.assertAllowed(command, marker=False, cwd=self.task_dir)

    def test_without_a_gate_path_takes_the_run_id_from_the_hooks_own_working_copy(self):
        # The gate's review of this change: with only the agent marker set, the hook must read the run id
        # where task_simulator.sh does, from the working copy it sits in, not from the folder a command runs in.
        clone = os.path.join(self.scratch, "clone")
        tools = os.path.join(clone, "ios", "Tools")
        hooks = os.path.join(clone, ".claude", "hooks")
        os.makedirs(tools)
        os.makedirs(hooks)
        for name in os.listdir(os.path.join(REPO, ".claude", "hooks")):  # the hook and every module it imports
            if name.endswith(".py"):
                shutil.copy(os.path.join(REPO, ".claude", "hooks", name), hooks)
        clone_udid = "7F8A9B1C-2D3E-4F5A-6B7C-8D9E0F1A2B3C"
        self.record(clone_udid, "PL-run clone iPhone 18 Pro")
        hook = os.path.join(hooks, "gate-agent-guard.py")
        own = "%s -destination 'platform=iOS Simulator,id=%s' test" % (XCODEBUILD, clone_udid)
        self.assertAllowed(DEVELOPER_DIR + own, cwd=tools, hook=hook)
        task = "%s -destination 'platform=iOS Simulator,id=%s' test" % (XCODEBUILD, TASK_UDID)
        result = self.hook(DEVELOPER_DIR + task, cwd=tools, hook=hook)
        self.assertEqual(result.returncode, 2, "allowed: %r" % task)
        self.assertIn(REFUSED, result.stderr)
        self.assertIn("PL-run clone <device>", result.stderr)

if __name__ == "__main__":
    unittest.main()
