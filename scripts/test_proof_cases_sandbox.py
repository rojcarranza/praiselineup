#!/usr/bin/env python3
"""The proofs' cases and the Mac's sandbox: in a session whose commands run in one, as Claude Code's do, and in the one each program gets.

Why these tests exist: in such a session, R24's replay said only that the app's files did not build, since macOS starts no sandbox inside
another and Swift starts its own for each build. The proof check has to build and run the cases there, or say plainly what the sandbox refuses.
And the programs left some 80,000 settings files in the person's own ~/Library/Preferences, until no app on that Mac could save a setting
(issue #1686). A program that build.sh makes has to leave none there, in such a session too.
A session whose sandbox allows everything is one too, though a trial sandbox that allows everything starts in it: each program and package
test run was refused there.
And macOS itself reaches for the person's Contacts some two seconds into a `swift test` run that holds the app's code, so none may open them.
Swift, macOS, its settings agent and the sandbox are the real ones; the package is a small one, so that a build takes seconds.
Run with: python3 scripts/test_proof_cases_sandbox.py
"""

import os
import plistlib
import pwd
import shutil
import subprocess
import sys
import tempfile
import time
import unittest
import uuid

REPO = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
CASES = os.path.join(REPO, "proofs", "cases")

MANIFEST = """// swift-tools-version: 6.2
import PackageDescription
let package = Package(name: "Small", targets: [.executableTarget(name: "PROGRAM")])
"""
# Saves a file whole, as the app's store does, which macOS does by way of its own temporary folder in a sandbox.
PROGRAM = """import Foundation
let file = URL(fileURLWithPath: CommandLine.arguments[1])
try Data("saved".utf8).write(to: file, options: .atomic)
print(try String(contentsOf: file, encoding: .utf8))
"""
# Saves settings as the pretend phones do: its own, a suite it keeps and a suite it removes, each all the way to where macOS keeps it.
SETTINGS = """import Foundation
let program = ProcessInfo.processInfo.processName
for suite in [program, program + "-kept", program + "-removed"] {
    let settings = suite == program ? UserDefaults.standard : UserDefaults(suiteName: suite)!
    settings.set("Anna", forKey: "name")
    CFPreferencesAppSynchronize(suite as CFString)
}
func name(_ suite: String) -> String { UserDefaults(suiteName: suite)!.string(forKey: "name") ?? "nothing" }
print(UserDefaults.standard.string(forKey: "name") ?? "nothing", name(program + "-kept"), name(program + "-removed"))
UserDefaults.standard.removePersistentDomain(forName: program + "-removed")
CFPreferencesAppSynchronize((program + "-removed") as CFString)
print(name(program + "-removed"))
"""
# Says whether a program can reach Contacts: the service that hands them out, which it only looks up, and a file in a folder named as theirs.
CONTACTS = """import ctypes, sys
system = ctypes.CDLL(None)
service = ctypes.c_uint()
refused = system.bootstrap_look_up(ctypes.c_uint.in_dll(system, "bootstrap_port"), b"com.apple.contactsd.persistence", ctypes.byref(service))
try:
    folder = open(sys.argv[1]).read()
except PermissionError:
    folder = "refused"
print("service", "refused" if refused else "open", "folder", folder)
"""


def macos_temporary_folder():
    return os.path.realpath(subprocess.run(["getconf", "DARWIN_USER_TEMP_DIR"], capture_output=True, text=True, check=True).stdout.strip())


@unittest.skipUnless(shutil.which("sandbox-exec"), "only a Mac has this sandbox")
class SmallPackage(unittest.TestCase):
    def setUp(self):
        # It names a file of its own, since macOS does start a sandbox inside another that is the same.
        trial = '(version 1)(allow default)(deny file-read* (literal "/a-trial-of-these-tests"))'
        if subprocess.run(["sandbox-exec", "-p", trial, "/usr/bin/true"], capture_output=True).returncode:
            self.skipTest("this session is in a sandbox itself, and macOS starts none inside another")
        # Not the usual place, which is the folder these tests have the sandbox refuse.
        self.scratch = os.path.realpath(tempfile.mkdtemp(prefix="proof-cases-", dir="/tmp"))
        self.addCleanup(shutil.rmtree, self.scratch, True)
        self.temporary = os.path.join(self.scratch, "temporary")
        os.mkdir(self.temporary)

    def sandboxed(self, *command, writable):
        """The command in a sandbox that lets it write only to these folders and keeps it from macOS's settings agent, as Claude Code's does."""
        folders = " ".join(f'(subpath "{folder}")' for folder in ["/dev", *writable])
        agent = '(global-name "com.apple.cfprefsd.agent") (global-name "com.apple.cfprefsd.daemon")'
        profile = f"(version 1)(allow default)(deny mach-lookup {agent})(deny file-write*)(allow file-write* {folders})"
        # A folder the sandbox refuses stands for a computer that has built nothing yet.
        return self.sandboxed_by(profile, *command, CLANG_MODULE_CACHE_PATH="/private/var/tmp/refused-module-cache")

    def sandboxed_by(self, profile, *command, **extra):
        env = {**os.environ, "TMPDIR": self.temporary, **extra}
        return subprocess.run(
            ["sandbox-exec", "-p", profile, *command], input="", env=env, cwd=REPO, capture_output=True, text=True, timeout=600)

    def small_package(self, name="Saves", program=PROGRAM):
        package = os.path.join(self.scratch, "package")
        os.makedirs(os.path.join(package, "Sources", name))
        for script in ["build.sh", "settings-in-memory.sh"]:
            shutil.copy(os.path.join(CASES, "app", script), package)
        for path, text in [("Package.swift", MANIFEST.replace("PROGRAM", name)), (f"Sources/{name}/main.swift", program)]:
            with open(os.path.join(package, path), "w") as file:
                file.write(text)
        return package


class InASandbox(SmallPackage):
    def test_every_rules_cases_name_the_folder_the_sandbox_refuses(self):
        for script in ["R2.sh", "R5.sh", "R18.sh", "R20.sh", "R21.sh", "R24.sh", "R25.sh", "R28.sh", "R29.sh"]:
            with self.subTest(script):
                ran = self.sandboxed("sh", os.path.join(CASES, script), writable=[self.scratch, REPO])
                self.assertNotEqual(ran.returncode, 0)
                # scripts/proofs.sh shows the last line alone.
                last = (ran.stdout + ran.stderr).strip().splitlines()[-1]
                self.assertIn(f"this session's sandbox refuses writes to {macos_temporary_folder()}", last)
                self.assertIn("sandbox.filesystem.allowWrite", last)

    def test_a_program_builds_and_saves_once_that_folder_is_allowed(self):
        package = self.small_package()
        writable = [self.scratch, macos_temporary_folder()]
        built = self.sandboxed("sh", os.path.join(package, "build.sh"), "Saves", writable=writable)
        self.assertEqual(built.returncode, 0, built.stderr[-2000:])
        ran = self.sandboxed(built.stdout.strip(), os.path.join(self.scratch, "file"), writable=writable)
        self.assertEqual((ran.stdout, ran.stderr), ("saved\n", ""))

    def test_a_program_builds_and_starts_in_a_sandbox_that_allows_everything(self):
        built = self.sandboxed_by("(version 1)(allow default)", "sh", os.path.join(self.small_package(), "build.sh"), "Saves")
        self.assertEqual(built.returncode, 0, built.stderr[-2000:])
        ran = self.sandboxed_by("(version 1)(allow default)", built.stdout.strip(), os.path.join(self.scratch, "file"))
        self.assertEqual(ran.stdout, "saved\n", ran.stderr[-2000:])
        # Nothing there keeps its settings in memory, which it has to say.
        self.assertIn("may leave files in ~/Library/Preferences", ran.stderr)

    def test_a_package_folder_the_sandbox_refuses_is_named_too(self):
        package = self.small_package()
        ran = self.sandboxed("sh", os.path.join(package, "build.sh"), "Saves", writable=[self.temporary, macos_temporary_folder()])
        self.assertNotEqual(ran.returncode, 0)
        last = ran.stderr.strip().splitlines()[-1]
        self.assertIn("the app's files did not build for the Mac", last)
        self.assertIn(package, last)


class Settings(SmallPackage):
    def setUp(self):
        super().setUp()
        # A name of its own, since macOS keeps one file for all programs of a name.
        self.name = f"Settings{uuid.uuid4().hex}"
        # The person's own home folder, whatever HOME says: macOS asks the account.
        self.preferences = os.path.join(pwd.getpwuid(os.getuid()).pw_dir, "Library", "Preferences")
        self.addCleanup(self.remove_left)
        home = os.path.join(self.scratch, "home")
        os.mkdir(home)
        built = subprocess.run(["sh", os.path.join(self.small_package(self.name, SETTINGS), "build.sh"), self.name],
                               capture_output=True, text=True, timeout=600)
        self.assertEqual(built.returncode, 0, built.stderr[-2000:])
        self.command = ["env", f"CFFIXED_USER_HOME={home}", built.stdout.strip()]

    def left(self):
        return sorted(name.replace(self.name, "<program>") for name in os.listdir(self.preferences) if self.name in name)

    def remove_left(self):
        # The agent writes what a removal leaves a moment later, and would make a file deleted before that again.
        removed = os.path.join(self.preferences, f"{self.name}-removed.plist")
        end = time.monotonic() + 5
        while os.path.exists(removed) and time.monotonic() < end:
            with open(removed, "rb") as file:
                if not plistlib.load(file):
                    break
            time.sleep(0.05)
        for name in self.left():
            os.remove(os.path.join(self.preferences, name.replace("<program>", self.name)))

    def check(self, ran):
        # What a program saved it reads back, and what it removed is gone: the rules' cases go by both.
        self.assertEqual(ran.stdout, "Anna Anna Anna\nnothing\n", ran.stderr[-2000:])
        self.assertEqual(self.left(), [])

    def test_a_program_leaves_no_settings_file_in_the_persons_own_folder(self):
        self.check(subprocess.run(self.command, capture_output=True, text=True, timeout=60))

    def test_a_program_leaves_none_in_such_a_session_either(self):
        self.check(self.sandboxed(*self.command, writable=[self.scratch]))


class Contacts(SmallPackage):
    def test_a_program_cannot_open_the_persons_contacts(self):
        people = os.path.join(self.scratch, "Library", "Application Support", "AddressBook", "people")
        os.makedirs(os.path.dirname(people))
        with open(people, "w") as file:
            file.write("open")
        ran = subprocess.run(["sh", os.path.join(CASES, "app", "settings-in-memory.sh"), sys.executable, "-c", CONTACTS, people],
                             capture_output=True, text=True, timeout=60)
        self.assertEqual(ran.stdout, "service refused folder refused\n", ran.stderr[-2000:])


if __name__ == "__main__":
    unittest.main()
