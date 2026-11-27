#!/usr/bin/env python3
"""Test that the install scripts put the Google and Spotify client ids into the build they make (PLS-262 follow-up).

Intent (the captain's report that PraiseLineup on the iPhone and iPad had no Sign in with Google): install_common.sh's
get_code builds a clean clone of main, which has no git-ignored Google.local.xcconfig or Spotify.local.xcconfig, so the
installed app carried empty ids and offered neither Google sign-in nor the Spotify player. get_code must run
write_google_config.sh and write_spotify_config.sh in the clone it builds.

The test runs the real install_common.sh get_code on a scratch clone of a scratch origin with a stand-in infisical on
PATH that answers with fake ids, so no real secret is read. Run with: python3 ios/Tools/test_install_config.py
"""

import os
import shutil
import subprocess
import tempfile
import unittest

TOOLS = os.path.dirname(os.path.abspath(__file__))
IOS = os.path.dirname(TOOLS)

# Stand-ins shaped like the real ids (a Google iOS client id, a 32-character Spotify client id), since the writers refuse any other answer.
FAKE = {"GOOGLE_IOS_CLIENT_ID": "123456789012-abcdefghijklmnopqrstuvwxyz012345.apps.googleusercontent.com",
        "SPOTIFY_CLIENT_ID": "0123456789abcdef0123456789abcdef"}


def git(*args, cwd):
    subprocess.run(["git", *args], cwd=cwd, check=True, capture_output=True)


class InstallWritesClientIds(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.mkdtemp()
        self.addCleanup(shutil.rmtree, self.tmp, True)
        origin = os.path.join(self.tmp, "origin")
        for folder in ("Tools", "Config"):
            shutil.copytree(os.path.join(IOS, folder), os.path.join(origin, "ios", folder),
                            ignore=shutil.ignore_patterns("*.local.xcconfig", "__pycache__"))
        git("init", "-q", "-b", "main", cwd=origin)
        git("add", "-A", cwd=origin)
        git("-c", "user.name=t", "-c", "user.email=t@t", "commit", "-q", "-m", "x", cwd=origin)
        self.work = os.path.join(self.tmp, "work")
        git("clone", "-q", origin, self.work, cwd=self.tmp)
        self.home = os.path.join(self.tmp, "home")
        os.makedirs(self.home)
        bin_dir = os.path.join(self.tmp, "bin")
        os.makedirs(bin_dir)
        stub = os.path.join(bin_dir, "infisical")
        with open(stub, "w") as f:
            f.write('#!/bin/sh\nfor a in "$@"; do case $a in\n')
            for name, value in FAKE.items():
                f.write(f"{name}) echo {value}; exit 0;;\n")
            f.write("esac; done\nexit 1\n")
        os.chmod(stub, 0o755)
        self.env = {**os.environ, "HOME": self.home, "PATH": bin_dir + os.pathsep + os.environ["PATH"],
                    "GIT_TERMINAL_PROMPT": "0"}

    def run_get_code(self, *args):
        driver = os.path.join(self.work, "ios", "Tools", "driver.sh")
        with open(driver, "w") as f:
            f.write('. "$(dirname "$0")/install_common.sh"\nthis_copy=no\n[ "${1:-}" = --this-copy ] && this_copy=yes\n'
                    'start PraiseLineup-test\nget_code\n')
        out = subprocess.run(["sh", driver, *args], env=self.env, capture_output=True, text=True)
        self.assertEqual(out.returncode, 0, out.stdout + out.stderr)
        for secret in FAKE.values():
            self.assertNotIn(secret, out.stdout + out.stderr)
        return os.path.join(self.home, "Library", "Caches", "PraiseLineup-test", "source") if not args else self.work

    def check(self, source):
        for file, setting, key in (("Google.local.xcconfig", "PL_GOOGLE_CLIENT_ID", "GOOGLE_IOS_CLIENT_ID"),
                                   ("Spotify.local.xcconfig", "PL_SPOTIFY_CLIENT_ID", "SPOTIFY_CLIENT_ID")):
            path = os.path.join(source, "ios", "Config", file)
            self.assertTrue(os.path.exists(path), f"{file} was not written into the build")
            with open(path) as f:
                self.assertEqual(f.read(), f"{setting} = {FAKE[key]}\n")

    def test_clean_clone_gets_both_ids(self):
        self.check(self.run_get_code())

    def test_this_copy_gets_both_ids(self):
        self.check(self.run_get_code("--this-copy"))


if __name__ == "__main__":
    unittest.main()
