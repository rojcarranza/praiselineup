#!/usr/bin/env python3
"""Tests that a build leaves nothing on the Mac once its checkout is removed (build_in_checkout.sh and the scripts that run it).

Intent (issue #1306): on 16 December 2026 Xcode's DerivedData held 938 PraiseLineup build folders, 477 GB, and one of them belonged to a
checkout that still existed. Each gate and task build in a new checkout made a new one, and removing the checkout left it there. No test
saw it, because every test of these scripts has a stand-in for xcodebuild, and only the real one picks where a build goes.

So these tests build with the real xcodebuild: a small project of the app's name with no source files, in a git worktree as a task's
checkout is one, with a scratch home folder, so the Mac's own DerivedData is neither read nor written. Only the simulator is a stand-in.
Run with: python3 ios/Tools/test_build_in_checkout.py
"""

import getpass
import os
import plistlib
import shutil
import subprocess
import tempfile
import unittest

TOOLS = os.path.dirname(os.path.abspath(__file__))
SCRIPTS = ("build_in_checkout.sh", "gate_unit_tests.sh", "make_gate_simulator.sh", "task_simulator.sh", "one_place_per_task.sh", "simulator_line.sh",
           "unused_simulators.sh", "slim_simulators.sh",
           "remove_app.sh", "close_pasteboard_link.sh", "keep_keys_on_screen.sh", "ios_project.sh", "store_look.sh", "compare_screenshots.sh",
           "with_share_page.sh", "with_local_server.sh")
UDID = "8103A495-CFBE-40FF-89D0-418FE5CE2685"
STOCK_UDID = "2B7E0C64-91D3-4F58-A6E2-5C0D8F3B1A97"

# One target with nothing to compile: Xcode picks and makes the build folder as it does for the app, in about a second.
PROJECT = """// !$*UTF8*$!
{
	archiveVersion = 1;
	objectVersion = 77;
	objects = {
		A1 = {isa = PBXProject; buildConfigurationList = A2; mainGroup = A3; targets = (A4); };
		A2 = {isa = XCConfigurationList; buildConfigurations = (A5); defaultConfigurationName = Debug; };
		A3 = {isa = PBXGroup; children = (); sourceTree = "<group>"; };
		A4 = {isa = PBXAggregateTarget; buildConfigurationList = A6; buildPhases = (); dependencies = (); name = PraiseLineup; };
		A5 = {isa = XCBuildConfiguration; buildSettings = {}; name = Debug; };
		A6 = {isa = XCConfigurationList; buildConfigurations = (A7); defaultConfigurationName = Debug; };
		A7 = {isa = XCBuildConfiguration; buildSettings = {}; name = Debug; };
	};
	rootObject = A1;
}
"""
BUILD = ["xcodebuild", "-project", "ios/PraiseLineup.xcodeproj", "-scheme", "PraiseLineup"]

# The real xcodebuild builds the small project for whatever the script asked: it has no tests and there is no simulator to run them on.
XCODEBUILD = f'#!/bin/sh\nexec /usr/bin/{" ".join(BUILD)} build\n'
XCRUN = f"""#!/bin/sh
case "$*" in
  "simctl list devices"*)
    echo "== Devices =="
    echo "    PL-gate iPhone 18 Pro ({UDID}) (Shutdown) "
    echo "    PL-5ca1ab1e iPhone 18 Pro ({UDID}) (Shutdown) "
    echo "    PL-5ca1ab1e iPhone 18 Pro stock ({STOCK_UDID}) (Shutdown) " ;;
  "simctl clone"*) echo {UDID} ;;
  "simctl list -j runtimes available") echo '{{"runtimes": []}}' ;;
  "simctl list -j devices available") echo '{{"devices": {{}}}}' ;;
esac
exit 0
"""


class BuildsStayInTheCheckout(unittest.TestCase):
    def setUp(self):
        self.scratch = os.path.realpath(tempfile.mkdtemp(prefix="build-in-checkout-"))
        self.addCleanup(shutil.rmtree, self.scratch, True)
        bins, self.home, tmp = (os.path.join(self.scratch, name) for name in ("bin", "home", "tmp"))
        for folder in (bins, self.home, tmp):
            os.makedirs(folder)
        for name, text in (("xcodebuild", XCODEBUILD), ("xcrun", XCRUN), ("caffeinate", "#!/bin/sh\nexit 0\n")):
            with open(os.path.join(bins, name), "w") as f:
                f.write(text)
            os.chmod(os.path.join(bins, name), 0o755)
        # Xcode takes the home folder from CFFIXED_USER_HOME, the scripts from HOME.
        self.env = dict(os.environ, PATH=bins + os.pathsep + os.environ["PATH"], HOME=self.home, CFFIXED_USER_HOME=self.home, TMPDIR=tmp,
                        PL_BACKEND_DIR=os.path.join(self.scratch, "no-backend"))
        self.clone = os.path.join(self.scratch, "clone")
        os.makedirs(os.path.join(self.clone, "ios", "PraiseLineup.xcodeproj"))
        os.makedirs(os.path.join(self.clone, "ios", "Tools"))
        with open(os.path.join(self.clone, "ios", "PraiseLineup.xcodeproj", "project.pbxproj"), "w") as f:
            f.write(PROJECT)
        for name in SCRIPTS:
            shutil.copy(os.path.join(TOOLS, name), os.path.join(self.clone, "ios", "Tools", name))
        for name in (".gitignore", "ios/.gitignore"):
            shutil.copy(os.path.join(TOOLS, "..", "..", name), os.path.join(self.clone, name))
        self.git("init", "--quiet")
        self.git("add", ".")
        self.git("-c", "user.name=t", "-c", "user.email=t@example.com", "commit", "--quiet", "-m", "the project")

    def git(self, *arguments):
        return subprocess.run(["git", "-C", self.clone, *arguments], env=self.env, check=True, capture_output=True, text=True).stdout

    def checkout(self):
        path = tempfile.mkdtemp(prefix="checkout-", dir=self.scratch)
        self.git("worktree", "add", "--quiet", "--detach", path)
        return path

    def run_in(self, checkout, *command):
        # Only for a command that hangs: a real Xcode build takes minutes while other builds fill the Mac.
        return subprocess.run(command, cwd=checkout, env=self.env, capture_output=True, text=True, timeout=900)

    def left_on_the_mac(self):
        """The PraiseLineup build folders in the home folder's DerivedData."""
        folder = os.path.join(self.home, "Library", "Developer", "Xcode", "DerivedData")
        return [name for name in (os.listdir(folder) if os.path.isdir(folder) else []) if name.startswith("PraiseLineup")]

    def test_removing_the_checkout_of_a_build_leaves_no_build_folder(self):
        commands = {
            "the gate": ["sh", "ios/Tools/gate_unit_tests.sh", "-only-testing:PraiseLineupTests"],
            "a task's run": ["sh", "ios/Tools/task_simulator.sh", "run", "--task", "5ca1ab1e", "--no-udid", "--", *BUILD, "test"],
            "the picture comparison": ["sh", "ios/Tools/compare_screenshots.sh", "check", STOCK_UDID],
            "the share page's run": ["sh", "ios/Tools/with_share_page.sh", *BUILD, "test"],
        }
        for name, command in commands.items():
            with self.subTest(name):
                checkout = self.checkout()
                built = self.run_in(checkout, *command)
                self.assertEqual(built.returncode, 0, built.stdout + built.stderr)
                self.assertTrue(os.path.isdir(os.path.join(checkout, "DerivedData", "PraiseLineup", "Build")), built.stdout)
                # No --force: git refuses to remove a checkout in which the build left a file it does not ignore.
                self.git("worktree", "remove", checkout)
                self.assertFalse(os.path.exists(checkout))
                self.assertEqual(self.left_on_the_mac(), [])

    def test_a_bare_build_after_a_script_that_readies_a_run_stays_in_the_checkout(self):
        """task_simulator.sh up is followed by commands of the task's own; with_local_server.sh stops here for want of a backend."""
        for name, status, command in (("up", 0, ["task_simulator.sh", "up", "--task", "5ca1ab1e"]), ("the local server", 1, ["with_local_server.sh", "true"])):
            with self.subTest(name):
                checkout = self.checkout()
                readied = self.run_in(checkout, "sh", os.path.join("ios", "Tools", command[0]), *command[1:])
                self.assertEqual(readied.returncode, status, readied.stderr)
                built = self.run_in(checkout, *BUILD, "build")
                self.assertEqual(built.returncode, 0, built.stdout + built.stderr)
                self.assertEqual(self.left_on_the_mac(), [])

    def test_a_place_the_person_chose_and_their_other_settings_stay(self):
        """Xcode writes Default when the person changes another setting of the project; only a place of their own is a choice of a place."""
        others = {"BuildLocationStyle": "UseAppPreferences", "ShowSharedSchemesAutomaticallyEnabled": False}
        chosen = {"DerivedDataLocationStyle": "AbsolutePath", "DerivedDataCustomLocation": "/Volumes/Builds"}
        inside = {"DerivedDataLocationStyle": "WorkspaceRelativePath", "DerivedDataCustomLocation": "../DerivedData"}
        for name, before, after in (("chosen", chosen, chosen), ("default", {"DerivedDataLocationStyle": "Default"}, inside), ("unset", {}, inside)):
            with self.subTest(name):
                checkout = self.checkout()
                folder = os.path.join(checkout, "ios", "PraiseLineup.xcodeproj", "project.xcworkspace", "xcuserdata", getpass.getuser() + ".xcuserdatad")
                os.makedirs(folder)
                settings = os.path.join(folder, "WorkspaceSettings.xcsettings")
                with open(settings, "wb") as f:
                    plistlib.dump({**others, **before}, f)
                done = self.run_in(checkout, "sh", "ios/Tools/build_in_checkout.sh")
                self.assertEqual(done.returncode, 0, done.stderr)
                with open(settings, "rb") as f:
                    self.assertEqual(plistlib.load(f), {**others, **after})
                self.assertEqual(os.listdir(folder), ["WorkspaceSettings.xcsettings"])


if __name__ == "__main__":
    unittest.main()
