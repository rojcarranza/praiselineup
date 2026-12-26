#!/usr/bin/env python3
"""Tests that another iOS app can use the simulator and build scripts by changing ios_project.sh alone (PL-56: "make
PraiseLineup's iOS run tooling usable by another iOS app without edits to its code").

The scripts run as they are, beside a settings file for a made-up app, with test_task_simulator.py's stand-ins: no real
simulator is read, booted, shut down or deleted. That PraiseLineup's own settings keep its names and behaviour is what
test_task_simulator.py, test_booted_simulators.py and test_build_in_checkout.py test.
Run with: python3 ios/Tools/test_project_settings.py"""
import os
import plistlib
import subprocess
import unittest

from test_task_simulator import BASE_UDID, NEW_UDID, OTHER_APP, RUNTIMES_ALL, TASK, ScratchSimulators, settings

CLOSED_PL = "6A537B22-3A99-489B-985F-7CA842899011"
CLOSED_DEMO = "834A1AC5-C8C5-4557-BAE7-C074F6A24F18"
# Lines as `xcrun simctl list devices` prints them: the simulators of a closed PraiseLineup task and of one of this app.
BOTH_APPS = f"""== Devices ==
-- iOS 27.0 --
    PL-9fd58f4a iPhone 18 Pro ({CLOSED_PL}) (Booted)
    DEMO-0badc0de iPhone 18 Pro ({CLOSED_DEMO}) (Booted)
"""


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

    def also_used_by(self, prefixes):
        """The other apps that used the scripts on this Mac, as task_simulator.sh notes them; test_task_simulator.py's TwoApps has a
        second app note itself."""
        caches = os.path.join(self.home, "Library", "Caches", "praiselineup")
        os.makedirs(caches, exist_ok=True)
        with open(os.path.join(caches, "simulator-apps"), "w") as f:
            f.writelines(prefix + "\n" for prefix in prefixes)

    def run_script(self, *words):
        result = subprocess.run(["sh", self.script, *words], env=self.env, capture_output=True, text=True, timeout=60)
        self.assertEqual(result.returncode, 0, result.stderr)
        return result


class AnotherApp(ScratchOtherApp):
    def test_a_run_uses_the_apps_prefix_device_and_bundle(self):
        self.reads("== Devices ==\n-- iOS 27.0 --\n")
        self.has_runtimes(RUNTIMES_ALL)
        self.run_script("run", "--task", TASK, "--device", "ipad", "--", "true")
        made = self.changes()
        self.assertIn("simctl create DEMO-base iOS-27-1 iPhone Duo ", made)
        self.assertIn(f"simctl clone {BASE_UDID} DEMO-{TASK} iPhone Duo\n", made)
        self.assertIn(f"simctl uninstall {NEW_UDID} com.example.demo\n", made)

    def test_the_apps_own_runtime_setting_is_read(self):
        self.reads("== Devices ==\n-- iOS 27.0 --\n")
        self.env["DEMO_SIM_RUNTIME"] = "com.apple.CoreSimulator.SimRuntime.iOS-27-2"
        self.run_script("run", "--task", TASK, "--", "true")
        self.assertIn("simctl create DEMO-base iOS-27-2 iPhone 18 Pro ", self.changes())

    def test_another_apps_simulators_are_neither_listed_swept_nor_deleted(self):
        self.also_used_by(["PL"])
        os.makedirs(os.path.join(self.home, "Library", "Application Support", "infinitary", "worktrees"))
        self.reads(BOTH_APPS)
        listed = self.run_script("list").stdout
        self.assertEqual(listed.split(), ["DEMO-0badc0de", "iPhone", "18", "Pro", f"({CLOSED_DEMO})", "(Booted)"])
        self.run_script("sweep")
        self.assertEqual(self.changes(), f"simctl shutdown {CLOSED_DEMO}\n")
        self.runs([(70001, "xcodebuild", f"xcodebuild -destination id={CLOSED_PL} test")])
        self.run_script("up", "--task", TASK)
        self.assertIn(f"simctl delete {CLOSED_DEMO}\n", self.changes())
        self.assertNotIn(CLOSED_PL, self.changes())
        self.runs([])
        self.run_script("up", "--task", TASK)
        # Its place in the limit all apps share is given up; the simulator is PraiseLineup's to delete.
        self.assertIn(f"simctl shutdown {CLOSED_PL}\n", self.changes())
        self.assertNotIn(f"simctl delete {CLOSED_PL}", self.changes())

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
    """Rule, from the task's words ("count every app using the iOS run kit on one Mac, leaving simulators in use untouched")
    and docs/IOS-RUNS.md: the script deletes only its own app's task simulators, and shuts down only those, its own base ones and
    the task simulators of apps that use these scripts on the same Mac, never one with any other name. Bounded check: every app
    prefix below, with no other app or any one of the others also using the scripts, against every name made of one of those
    prefixes and one of those endings, all booted at once and every task closed."""

    # Prefixes that contain one another, which a pattern with a missing anchor or separator would confuse.
    PREFIXES = ("PL", "DEMO", "P", "PLX", "XPL", "pl", "PL2")
    # A task id, the base, then what is neither: other scripts' names and ids one character off.
    ENDINGS = ("0badc0de", "base", "gate", "nightly run 42", "0BADC0DE", "0badc0d", "0badc0de1")

    def test_no_other_simulator_is_shut_down_or_deleted(self):
        os.makedirs(os.path.join(self.home, "Library", "Application Support", "infinitary", "worktrees"))
        names = [f"{prefix}-{ending} iPhone 18 Pro" for prefix in self.PREFIXES for ending in self.ENDINGS] + ["iPhone 18 Pro"]
        udids = {name: f"00000000-0000-4000-8000-{number:012X}" for number, name in enumerate(names)}
        everything = "== Devices ==\n-- iOS 27.0 --\n" + "".join(f"    {name} ({udids[name]}) (Booted)\n" for name in names)

        def touched(*words):
            open(self.marks, "w").close()
            # The task's own simulator is booted too, so up has none to make.
            self.reads(everything + f"    {prefix}-{TASK} iPhone 18 Pro ({NEW_UDID}) (Booted)\n")
            self.run_script(*words)
            done = {command: {line.split()[2] for line in self.changes().splitlines() if line.startswith(f"simctl {command} ")}
                    for command in ("shutdown", "delete")}
            return tuple({name for name, udid in udids.items() if udid in done[command]} for command in ("shutdown", "delete"))

        for prefix in self.PREFIXES:
            self.write_settings(**dict(OTHER_APP, prefix=prefix))
            task, base = f"{prefix}-0badc0de iPhone 18 Pro", f"{prefix}-base iPhone 18 Pro"
            for other in (None, *(p for p in self.PREFIXES if p != prefix)):
                with self.subTest(prefix, other=other):
                    self.also_used_by([other] if other else [])
                    others = {f"{other}-0badc0de iPhone 18 Pro"} if other else set()
                    self.assertEqual(touched("up", "--task", TASK), ({task} | others, {task}))
            with self.subTest(prefix, command="sweep"):
                self.assertEqual(touched("sweep"), ({task, base}, set()))


if __name__ == "__main__":
    unittest.main()
