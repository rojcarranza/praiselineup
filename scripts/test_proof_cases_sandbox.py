#!/usr/bin/env python3
"""The proofs' cases in a session whose commands run in a Mac sandbox, as Claude Code's do.

Why these tests exist: there, R24's replay said only that the app's files did not build, since macOS starts no sandbox inside another and
Swift starts its own for each build. The proof check has to build and run the cases there, or say plainly what the sandbox refuses.
Swift, macOS and the sandbox are the real ones; the package is a small one, so that a build takes seconds.
Run with: python3 scripts/test_proof_cases_sandbox.py
"""

import os
import shutil
import subprocess
import tempfile
import unittest

REPO = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
CASES = os.path.join(REPO, "proofs", "cases")

MANIFEST = """// swift-tools-version: 6.2
import PackageDescription
let package = Package(name: "Small", targets: [.executableTarget(name: "Saves")])
"""
# Saves a file whole, as the app's store does, which macOS does by way of its own temporary folder in a sandbox.
PROGRAM = """import Foundation
let file = URL(fileURLWithPath: CommandLine.arguments[1])
try Data("saved".utf8).write(to: file, options: .atomic)
print(try String(contentsOf: file, encoding: .utf8))
"""


def macos_temporary_folder():
    return os.path.realpath(subprocess.run(["getconf", "DARWIN_USER_TEMP_DIR"], capture_output=True, text=True, check=True).stdout.strip())


@unittest.skipUnless(shutil.which("sandbox-exec"), "only a Mac has this sandbox")
class InASandbox(unittest.TestCase):
    def setUp(self):
        if subprocess.run(["sandbox-exec", "-p", "(version 1)(allow default)", "/usr/bin/true"], capture_output=True).returncode:
            self.skipTest("this session is in a sandbox itself, and macOS starts none inside another")
        # Not the usual place, which is the folder these tests have the sandbox refuse.
        self.scratch = os.path.realpath(tempfile.mkdtemp(prefix="proof-cases-", dir="/tmp"))
        self.addCleanup(shutil.rmtree, self.scratch, True)
        self.temporary = os.path.join(self.scratch, "temporary")
        os.mkdir(self.temporary)

    def sandboxed(self, *command, writable):
        """The command in a sandbox that lets it write only to these folders, as Claude Code's does."""
        folders = " ".join(f'(subpath "{folder}")' for folder in ["/dev", *writable])
        profile = f"(version 1)(allow default)(deny file-write*)(allow file-write* {folders})"
        # A folder the sandbox refuses stands for a computer that has built nothing yet.
        env = {**os.environ, "TMPDIR": self.temporary, "CLANG_MODULE_CACHE_PATH": "/private/var/tmp/refused-module-cache"}
        return subprocess.run(
            ["sandbox-exec", "-p", profile, *command], input="", env=env, cwd=REPO, capture_output=True, text=True, timeout=600)

    def small_package(self):
        package = os.path.join(self.scratch, "package")
        os.makedirs(os.path.join(package, "Sources", "Saves"))
        shutil.copy(os.path.join(CASES, "app", "build.sh"), package)
        for path, text in [("Package.swift", MANIFEST), ("Sources/Saves/main.swift", PROGRAM)]:
            with open(os.path.join(package, path), "w") as file:
                file.write(text)
        return package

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
        self.assertEqual(ran.stdout, "saved\n", ran.stderr[-2000:])

    def test_a_package_folder_the_sandbox_refuses_is_named_too(self):
        package = self.small_package()
        ran = self.sandboxed("sh", os.path.join(package, "build.sh"), "Saves", writable=[self.temporary, macos_temporary_folder()])
        self.assertNotEqual(ran.returncode, 0)
        last = ran.stderr.strip().splitlines()[-1]
        self.assertIn("the app's files did not build for the Mac", last)
        self.assertIn(package, last)


if __name__ == "__main__":
    unittest.main()
