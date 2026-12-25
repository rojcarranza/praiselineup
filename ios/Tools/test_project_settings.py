#!/usr/bin/env python3
"""Tests that another iOS app can use the simulator and build scripts by changing ios_project.sh alone (PL-56: "make
PraiseLineup's iOS run tooling usable by another iOS app without edits to its code").

The scripts run as they are, beside a settings file for a made-up app, with test_task_simulator.py's stand-ins: no real
simulator is read, booted, shut down or deleted. That PraiseLineup's own settings keep its names and behaviour is what
test_task_simulator.py, test_booted_simulators.py and test_build_in_checkout.py test.
Run with: python3 ios/Tools/test_project_settings.py"""
import os
import plistlib
import re
import subprocess
import unittest

from test_task_simulator import BASE_UDID, NEW_UDID, RUNTIMES_ALL, TASK, TOOLS, ScratchSimulators

OTHER_APP = {
    "prefix": "DEMO",
    "scheme": "Demo",
    "project": "apps/ios/$scheme.xcodeproj",
    "bundle_id": "com.example.demo",
    "ipad": '"iPhone Duo"',
    "cache": "demo",
}
OPEN_PL = "6A537B22-3A99-489B-985F-7CA842899011"
CLOSED_DEMO = "834A1AC5-C8C5-4557-BAE7-C074F6A24F18"
# Lines as `xcrun simctl list devices` prints them: a PraiseLineup task's simulator and one of this app's closed task.
BOTH_APPS = f"""== Devices ==
-- iOS 27.0 --
    PL-9fd58f4a iPhone 18 Pro ({OPEN_PL}) (Booted)
    DEMO-0badc0de iPhone 18 Pro ({CLOSED_DEMO}) (Booted)
"""


def settings(**changes):
    with open(os.path.join(TOOLS, "ios_project.sh")) as f:
        text = f.read()
    for key, value in changes.items():
        text, count = re.subn(rf"(?m)^{key}=.*$", f"{key}={value}", text)
        assert count == 1, key
    return text


class ScratchOtherApp(ScratchSimulators):
    """A checkout of the made-up app, holding the scripts as they are."""

    def setUp(self):
        super().setUp()
        self.checkout = os.path.join(self.tmp.name, "other")
        tools = os.path.join(self.checkout, "ios", "Tools")
        self.script = self.copy_scripts(tools)
        self.write_settings(**OTHER_APP)
        self.env["DEMO_SIM_POLL"] = "0.1"
        self.env.pop("DEMO_SIM_RUNTIME", None)

    def write_settings(self, **changes):
        with open(os.path.join(self.checkout, "ios", "Tools", "ios_project.sh"), "w") as f:
            f.write(settings(**changes))

    def run_script(self, *words):
        result = subprocess.run(["sh", self.script, *words], env=self.env, capture_output=True, text=True, timeout=60)
        self.assertEqual(result.returncode, 0, result.stderr)
        return result

class AnotherApp(ScratchOtherApp):
    def test_a_run_uses_the_apps_prefix_device_bundle_and_cache(self):
        self.reads("== Devices ==\n-- iOS 27.0 --\n")
        self.has_runtimes(RUNTIMES_ALL)
        self.run_script("run", "--task", TASK, "--device", "ipad", "--", "true")
        made = self.changes()
        self.assertIn("simctl create DEMO-base iOS-27-1 iPhone Duo ", made)
        self.assertIn(f"simctl clone {BASE_UDID} DEMO-{TASK} iPhone Duo\n", made)
        self.assertIn(f"simctl uninstall {NEW_UDID} com.example.demo\n", made)
        caches = os.path.join(self.home, "Library", "Caches")
        self.assertTrue(os.path.exists(os.path.join(caches, "demo", "booted-simulators", NEW_UDID + ".idle")))
        self.assertFalse(os.path.exists(os.path.join(caches, "praiselineup")))

    def test_the_apps_own_runtime_setting_is_read(self):
        self.reads("== Devices ==\n-- iOS 27.0 --\n")
        self.env["DEMO_SIM_RUNTIME"] = "com.apple.CoreSimulator.SimRuntime.iOS-27-2"
        self.run_script("run", "--task", TASK, "--", "true")
        self.assertIn("simctl create DEMO-base iOS-27-2 iPhone 18 Pro ", self.changes())

    def test_another_apps_simulators_are_neither_listed_shut_down_nor_deleted(self):
        os.makedirs(os.path.join(self.home, "Library", "Application Support", "infinitary", "worktrees"))
        self.reads(BOTH_APPS)
        listed = self.run_script("list").stdout
        self.assertEqual(listed.split(), ["DEMO-0badc0de", "iPhone", "18", "Pro", f"({CLOSED_DEMO})", "(Booted)"])
        self.run_script("sweep")
        self.assertEqual(self.changes(), f"simctl shutdown {CLOSED_DEMO}\n")
        self.run_script("up", "--task", TASK)
        self.assertIn(f"simctl delete {CLOSED_DEMO}\n", self.changes())
        self.assertNotIn(OPEN_PL, self.changes())

    def test_builds_stay_in_the_checkout_wherever_the_project_is(self):
        for project, folder in (("apps/ios/$scheme.xcodeproj", "../../DerivedData"), ("ios/$scheme.xcodeproj", "../DerivedData"),
                                ("$scheme.xcodeproj", "DerivedData")):
            with self.subTest(project):
                self.write_settings(**dict(OTHER_APP, project=project))
                done = subprocess.run(["sh", "ios/Tools/build_in_checkout.sh"], cwd=self.checkout, env=self.env,
                                      capture_output=True, text=True, timeout=60)
                self.assertEqual(done.returncode, 0, done.stderr)
                written = os.path.join(self.checkout, project.replace("$scheme", "Demo"), "project.xcworkspace", "xcuserdata")
                (user,) = os.listdir(written)
                with open(os.path.join(written, user, "WorkspaceSettings.xcsettings"), "rb") as f:
                    self.assertEqual(plistlib.load(f)["DerivedDataCustomLocation"], folder)


class OnlyTheAppsOwnSimulators(ScratchOtherApp):
    """Rule, from task_simulator.sh's and docs/IOS-RUNS.md's words: the script shuts down only booted simulators named
    <its prefix>-<task id> or <its prefix>-base, and deletes only <its prefix>-<task id> ones of closed tasks, whatever
    other apps' and other names the Mac holds. Bounded check: every app prefix below against every name made of one of those
    prefixes and one of those endings, all booted at once."""

    # Prefixes that contain one another, which a pattern with a missing anchor or separator would confuse.
    PREFIXES = ("PL", "DEMO", "P", "PLX", "XPL", "pl", "PL2")
    # A task id, the base, then what is neither: other scripts' names and ids one character off.
    ENDINGS = ("0badc0de", "base", "gate", "nightly run 42", "0BADC0DE", "0badc0d", "0badc0de1")

    def test_no_other_simulator_is_shut_down_or_deleted(self):
        os.makedirs(os.path.join(self.home, "Library", "Application Support", "infinitary", "worktrees"))
        names = [f"{prefix}-{ending} iPhone 18 Pro" for prefix in self.PREFIXES for ending in self.ENDINGS] + ["iPhone 18 Pro"]
        udids = {name: f"00000000-0000-4000-8000-{number:012X}" for number, name in enumerate(names)}
        everything = "== Devices ==\n-- iOS 27.0 --\n" + "".join(f"    {name} ({udids[name]}) (Booted)\n" for name in names)

        def touched(command):
            done = {line.split()[2] for line in self.changes().splitlines() if line.startswith(f"simctl {command} ")}
            return {name for name, udid in udids.items() if udid in done}

        for prefix in self.PREFIXES:
            with self.subTest(prefix):
                self.write_settings(**dict(OTHER_APP, prefix=prefix))
                self.env[f"{prefix}_SIM_POLL"] = "0.1"
                task, base = f"{prefix}-0badc0de iPhone 18 Pro", f"{prefix}-base iPhone 18 Pro"
                for words, shut_down, deleted in ((("sweep",), {task, base}, set()), (("up", "--task", TASK), {task}, {task})):
                    open(self.marks, "w").close()
                    self.reads(everything)
                    self.run_script(*words)
                    self.assertEqual((touched("shutdown"), touched("delete")), (shut_down, deleted), words)


if __name__ == "__main__":
    unittest.main()
