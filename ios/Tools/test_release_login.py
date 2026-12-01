#!/usr/bin/env python3
"""Tests for the release login of ios/Tools/release.py upload (PLS-912).

Intent (PLS-912, the captain's words: "how to prevent to do this always manually?"): an upload runs without a person typing at it. The
captain's one tap on Infinitary's secret-approval card hands the upload its own Infisical machine login, and the App Store Connect key
it reads is the only thing that lets Apple take the build, so --confirm must match exactly or no key is read. Stand-ins for infisical
and xcodebuild, a throwaway repository, and stand-in key text shaped like Apple's; no real secret is read.
Run with: python3 ios/Tools/test_release_login.py
"""

import contextlib
import io
import os
import stat
import subprocess
import sys
import tempfile
import unittest

import release
import release_login
from release_fixture import FAKE_IDS, TOOLS, ReleaseCase

TOKEN = "stand-in-access-token"
CLIENT_ID, CLIENT_SECRET, PROJECT = "stand-in-client-id", "stand-in-client-secret", "00000000-0000-4000-8000-000000000001"
P8 = "-----BEGIN PRIVATE KEY-----\nMIGTAgEAMBMGByqGSM49AgEGCCqGSM49AwEHBHkwdwIBAQQg\n-----END PRIVATE KEY-----"  # secret-scan:allow stand-in key text
ASC = {"ASC_KEY_P8": P8, "ASC_KEY_ID": "ABCDE12345", "ASC_ISSUER_ID": "11111111-2222-4333-8444-555555555555"}
LOGIN = ({"INFISICAL_UNIVERSAL_AUTH_CLIENT_ID": CLIENT_ID, "INFISICAL_UNIVERSAL_AUTH_CLIENT_SECRET": CLIENT_SECRET}, PROJECT)


class ReleaseLoginTests(ReleaseCase):
    def setUp(self):
        super().setUp()
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.log = os.path.join(folder.name, "log")
        self.answers = os.path.join(folder.name, "answers")
        os.makedirs(self.answers)
        for key, value in {**FAKE_IDS, **ASC}.items():
            with open(os.path.join(self.answers, key), "w") as f:
                f.write(value + "\n")
        script = os.path.join(folder.name, "infisical")
        # `login` needs the two values in its environment and prints the token; `secrets get` needs that token, as the real one would.
        with open(script, "w") as f:
            f.write(f'''#!/bin/sh
echo "$1 $2 $3 project=$5 token=$INFISICAL_TOKEN" >> "{self.log}"
if [ "$1" = login ]; then
  [ "$INFISICAL_UNIVERSAL_AUTH_CLIENT_SECRET" = "{CLIENT_SECRET}" ] || {{ echo 'Message: bad client secret' >&2; exit 1; }}
  echo {TOKEN}; exit 0
fi
[ "$INFISICAL_TOKEN" = "{TOKEN}" ] || {{ echo "stand-in infisical: not signed in" >&2; exit 1; }}
[ -f "{self.answers}/$3" ] && exec cat "{self.answers}/$3"
exit 1
''')
        os.chmod(script, 0o755)
        old = os.environ["PATH"]
        os.environ["PATH"] = folder.name + os.pathsep + old
        self.addCleanup(os.environ.__setitem__, "PATH", old)

    def watching_runner(self, runner):
        """Wraps the xcodebuild stand-in to record, at the moment of each call, the key file's mode and text."""
        seen = []

        def watch(cmd, cwd):
            if "-authenticationKeyPath" in cmd:
                path = cmd[cmd.index("-authenticationKeyPath") + 1]
                seen.append((path, stat.S_IMODE(os.stat(path).st_mode), release.read(path), stat.S_IMODE(os.stat(os.path.dirname(path)).st_mode)))
            return runner(cmd, cwd)
        return seen, watch

    def expected(self):
        return f"0.2.0 (1) {self.passed}"

    def login_upload(self, runner, **kw):
        kw.setdefault("login", LOGIN)
        kw.setdefault("confirm_text", self.expected())
        return self.upload(False, lambda v, b, c: self.fail("the typed yes is not asked with the release login"), runner, **kw)

    def lines(self):
        return release.read(self.log) if os.path.exists(self.log) else ""

    def test_dry_run_checks_everything_prints_the_confirmation_and_builds_nothing(self):
        self.ready_repo()
        calls, runner = self.fake_xcodebuild()
        out = io.StringIO()
        with contextlib.redirect_stdout(out):
            self.assertEqual(self.upload(False, None, runner, dry_run=True), [])
        self.assertIn(f'--confirm "{self.expected()}"', out.getvalue())
        self.assert_nothing_built(calls)
        self.assertEqual(self.lines(), "", "a dry run reads nothing from Infisical")

    def test_dry_run_refuses_what_an_upload_refuses(self):
        self.ready_repo(passed=False)
        calls, runner = self.fake_xcodebuild()
        with self.assertRaises(release.ReleaseError) as raised:
            self.upload(False, None, runner, dry_run=True)
        self.assertIn("no passing nightly full run", str(raised.exception))

    def test_the_exact_confirmation_uploads_with_the_key_and_leaves_no_key_behind(self):
        self.ready_repo()
        calls, plain = self.fake_xcodebuild()
        seen, runner = self.watching_runner(plain)
        out, err = io.StringIO(), io.StringIO()
        with contextlib.redirect_stdout(out), contextlib.redirect_stderr(err):
            self.assertEqual(self.login_upload(runner), ["v0.2.0-b1"])
        self.assertEqual([c[1] for c in calls], ["archive", "-exportArchive"])
        for call in calls:
            self.assertEqual(call[call.index("-authenticationKeyID") + 1], "ABCDE12345")
            self.assertEqual(call[call.index("-authenticationKeyIssuerID") + 1], ASC["ASC_ISSUER_ID"])
            self.assertEqual(call[call.index("-authenticationKeyPath") + 1], seen[0][0])
            self.assertNotIn(P8, " ".join(call))
            self.assertNotIn(CLIENT_SECRET, " ".join(call))
        self.assertEqual([(mode, text, folder) for _, mode, text, folder in seen], [(0o600, P8 + "\n", 0o700)] * 2)
        self.assertFalse(os.path.exists(seen[0][0]), "the key file is removed when the run ends")
        self.assertEqual(self.archived_ids(calls)["PLGoogleClientID"], FAKE_IDS["GOOGLE_IOS_CLIENT_ID"])
        for secret in (P8, "MIGTAgEAMBMGByqGSM49", CLIENT_SECRET, TOKEN):
            self.assertNotIn(secret, out.getvalue() + err.getvalue())
        self.assertNotIn(f"token={TOKEN}\nlogin", self.lines())
        reads = [line for line in self.lines().splitlines() if line.startswith("secrets")]
        self.assertEqual(len(reads), 6, "three ids and three key values, each read with the login's token")
        self.assertTrue(all(line.endswith(f"token={TOKEN}") for line in reads))
        self.assertIn(f"project={PROJECT}", " ".join(reads))

    def test_any_other_confirmation_builds_nothing_and_reads_no_key(self):
        self.ready_repo()
        good = self.expected()
        for wrong in ("", "yes", good.replace("0.2.0", "0.2.1"), good.replace("(1)", "(2)"), good[:-1], good[:-32],
                      good + " ", good.upper()):
            calls, runner = self.fake_xcodebuild()
            with self.assertRaises(release.ReleaseError, msg=wrong) as raised:
                self.login_upload(runner, confirm_text=wrong)
            self.assertIn("nothing was built or uploaded", str(raised.exception))
            self.assertEqual((calls, self.repo.git("tag")), ([], ""), wrong)
            self.assertNotIn("ASC_KEY", self.lines(), wrong)

    def test_the_login_needs_a_confirmation_and_a_confirmation_needs_the_login(self):
        self.ready_repo()
        calls, runner = self.fake_xcodebuild()
        with self.assertRaises(release.ReleaseError) as raised:
            self.login_upload(runner, confirm_text=None)
        self.assertIn("--dry-run prints it", str(raised.exception))
        with self.assertRaises(release.ReleaseError) as raised:
            self.upload(False, lambda v, b, c: True, runner, confirm_text=self.expected())
        self.assertIn("belongs to the release login", str(raised.exception))
        self.assert_nothing_built(calls)

    def test_a_failed_archive_still_removes_the_key(self):
        self.ready_repo()
        calls, plain = self.fake_xcodebuild(archive_code=65)
        seen, runner = self.watching_runner(plain)
        with self.assertRaises(release.ReleaseError):
            self.login_upload(runner)
        self.assertEqual(len(seen), 1)
        self.assertFalse(os.path.exists(seen[0][0]))
        self.assertEqual(self.repo.git("tag"), "")

    def test_a_refused_login_or_a_missing_or_malformed_key_builds_nothing(self):
        self.ready_repo()
        cases = [("a wrong client secret", None, None, "bad client secret"),
                 ("no key text", "ASC_KEY_P8", None, "ASC_KEY_P8"),
                 ("text that is no key", "ASC_KEY_P8", "plain text", "not an App Store Connect private key"),
                 ("a short key id", "ASC_KEY_ID", "short", "not shaped like Apple's"),
                 ("an issuer that is no uuid", "ASC_ISSUER_ID", "not-a-uuid", "not shaped like Apple's")]
        for name, key, bad, said in cases:
            for k, v in ASC.items():
                release.write(os.path.join(self.answers, k), v + "\n")
            login = LOGIN
            if key is None:
                login = ({**LOGIN[0], "INFISICAL_UNIVERSAL_AUTH_CLIENT_SECRET": "wrong"}, PROJECT)
            elif bad is None:
                os.remove(os.path.join(self.answers, key))
            else:
                release.write(os.path.join(self.answers, key), bad + "\n")
            calls, runner = self.fake_xcodebuild()
            with self.assertRaises(release.ReleaseError, msg=name) as raised:
                self.login_upload(runner, login=login)
            self.assertIn(said, str(raised.exception), name)
            self.assertNotIn(CLIENT_SECRET, str(raised.exception))
            self.assertEqual((calls, self.repo.git("tag")), ([], ""), name)

    def test_the_login_comes_from_the_environment_and_a_half_login_is_refused(self):
        values = {**LOGIN[0], release_login.ASC_PROJECT_VAR: PROJECT}
        self.assertEqual(release_login.login_from_environ(values), LOGIN)
        self.assertEqual(release_login.login_from_environ({}), (None, None), "no login is a hand run")
        for missing in (*release_login.LOGIN_KEYS, release_login.ASC_PROJECT_VAR):
            half = {k: v for k, v in values.items() if k != missing}
            with self.assertRaises(release.ReleaseError, msg=missing) as raised:
                release_login.login_from_environ(half)
            self.assertIn(missing, str(raised.exception))
            self.assertNotIn(CLIENT_SECRET, str(raised.exception))

    def test_the_command_takes_the_login_from_its_environment_and_keeps_it_from_what_it_starts(self):
        self.ready_repo()
        script = os.path.join(TOOLS, "release.py")
        env = {**self.script_env(), **LOGIN[0], release_login.ASC_PROJECT_VAR: PROJECT}
        run = lambda *a: subprocess.run([sys.executable, script, "upload", "--commit", self.passed, *a], cwd=self.root,
                                        stdin=subprocess.DEVNULL, capture_output=True, text=True, env=env)
        done = run("--dry-run")
        self.assertEqual(done.returncode, 0, done.stderr)
        self.assertIn(f'--confirm "{self.expected()}"', done.stdout)
        done = run()
        self.assertEqual(done.returncode, 1)
        self.assertIn("--dry-run prints it", done.stderr)
        self.assertNotIn("Traceback", done.stderr)
        done = run("--confirm", self.expected() + "x")
        self.assertEqual(done.returncode, 1)
        self.assertIn("does not match", done.stderr)
        self.assertNotIn(CLIENT_SECRET, done.stdout + done.stderr)
        self.assertEqual(self.repo.git("tag"), "")


if __name__ == "__main__":
    unittest.main()
