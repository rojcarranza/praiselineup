#!/usr/bin/env python3
"""Tests for the release login of ios/Tools/release.py upload (PLS-912).

Intent (PLS-912, the captain's words: "how to prevent to do this always manually?"): an upload runs without a person typing at it. The
captain's one tap on Infinitary's secret-approval card hands the upload its own Infisical machine login, and the App Store Connect key
it reads is the only thing that lets Apple take the build, so --confirm must match exactly or no key is read. Stand-ins for infisical
and xcodebuild, a throwaway repository, and stand-in key text shaped like Apple's; no real secret is read.
Run with: python3 ios/Tools/test_release_login.py
"""

import contextlib
import glob
import io
import os
import stat
import subprocess
import sys
import tempfile
import time
import unittest

import release
import release_login
from release_fixture import FAKE_IDS, TOOLS, ReleaseCase

TOKEN = "stand-in-access-token"  # baseline:allow-secret: a made-up stand-in for this test
CLIENT_ID, CLIENT_SECRET, PROJECT = "stand-in-client-id", "stand-in-client-secret", "00000000-0000-4000-8000-000000000001"
P8 = "-----BEGIN PRIVATE KEY-----\nMIGTAgEAMBMGByqGSM49AgEGCCqGSM49AwEHBHkwdwIBAQQg\n-----END PRIVATE KEY-----"  # secret-scan:allow stand-in key text; baseline:allow-secret
ASC = {"ASC_API_KEY_P8": P8, "ASC_API_KEY_ID": "ABCDE12345", "ASC_API_ISSUER_ID": "11111111-2222-4333-8444-555555555555"}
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
[ -z "$INFISICAL_UNIVERSAL_AUTH_CLIENT_SECRET$PL_ASC_INFISICAL_PROJECT_ID" ] || {{ echo "stand-in infisical: the login leaked into a read" >&2; exit 1; }}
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
        self.assertIn("feature switches (technical release, new features ship off): none", out.getvalue())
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
            self.assertEqual(call[call.index("-authenticationKeyIssuerID") + 1], ASC["ASC_API_ISSUER_ID"])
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
            self.assertEqual(self.lines(), "", f"{wrong!r} must refuse before the login is used for anything")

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
                 ("no key text", "ASC_API_KEY_P8", None, "ASC_API_KEY_P8"),
                 ("text that is no key", "ASC_API_KEY_P8", "plain text", "not an App Store Connect private key"),
                 ("a short key id", "ASC_API_KEY_ID", "short", "not shaped like Apple's"),
                 ("an issuer that is no uuid", "ASC_API_ISSUER_ID", "not-a-uuid", "not shaped like Apple's")]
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

    def test_an_override_run_must_name_the_override_in_its_confirmation(self):
        self.ready_repo(passed=False)
        calls, runner = self.fake_xcodebuild()
        out = io.StringIO()
        with contextlib.redirect_stdout(out):
            self.upload(False, None, runner, override="fix for the church", dry_run=True)
        expected = self.expected() + " override: fix for the church"
        self.assertIn(f'--confirm "{expected}"', out.getvalue())
        for wrong in (self.expected(), self.expected() + " override: another reason"):
            with self.assertRaises(release.ReleaseError, msg=wrong):
                self.login_upload(runner, override="fix for the church", confirm_text=wrong)
            self.assertEqual((calls, self.repo.git("tag"), self.lines()), ([], "", ""), wrong)
        with contextlib.redirect_stdout(io.StringIO()):
            self.login_upload(runner, override="fix for the church", confirm_text=expected)
        self.assertIn("fix for the church", self.repo.git("tag", "-n1", "v0.2.0-b1"))

    def test_a_stopped_upload_removes_the_key_and_the_next_one_removes_what_a_killed_one_left(self):
        self.ready_repo()
        dead = subprocess.run([sys.executable, "-c", "import os; print(os.getpid())"], capture_output=True, text=True).stdout.strip()
        stale, live = (os.path.join(tempfile.gettempdir(), f"praiselineup-upload-{pid}-x", "asc") for pid in (dead, os.getpid()))
        for folder in (stale, live):
            os.makedirs(folder)
            release.write(os.path.join(folder, "AuthKey_STALE.p8"), "left behind\n")
        calls, plain = self.fake_xcodebuild()
        seen, watch = self.watching_runner(plain)
        self.login_upload(watch)
        self.assertFalse(os.path.exists(stale), "the next upload removes a key an earlier killed run left")
        self.assertTrue(os.path.exists(live), "and leaves the key of an upload that is still running")
        # The command turns SIGTERM into an exit, so the upload's finally removes the key of a run it stops.
        folder = tempfile.mkdtemp()
        self.addCleanup(subprocess.run, ["rm", "-rf", folder])
        waiter = os.path.join(folder, "xcodebuild")
        release.write(waiter, f'#!/bin/sh\nls -d "${{TMPDIR:-/tmp}}"/praiselineup-upload-*/asc > "{folder}/seen"\nsleep 30\n')
        os.chmod(waiter, 0o755)
        env = {**self.script_env(), **LOGIN[0], release_login.ASC_PROJECT_VAR: PROJECT, "TMPDIR": folder,
               "PATH": folder + os.pathsep + os.environ["PATH"]}
        self.repo.git("tag", "-d", "v0.2.0-b1")
        proc = subprocess.Popen([sys.executable, os.path.join(TOOLS, "release.py"), "upload", "--commit", self.passed, "--confirm",
                                 self.expected()], cwd=self.root, env=env, stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL,
                                stderr=subprocess.DEVNULL)
        for _ in range(200):
            if os.path.exists(os.path.join(folder, "seen")) and release.read(os.path.join(folder, "seen")).strip():
                break
            proc.poll()
            time.sleep(0.1)
        self.assertTrue(release.read(os.path.join(folder, "seen")).strip(), "the key folder exists while xcodebuild runs")
        proc.terminate()
        proc.wait(timeout=20)
        left = glob.glob(os.path.join(folder, "praiselineup-upload-*", "asc"))
        self.assertEqual(left, [], "SIGTERM leaves no key behind")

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
        # An xcodebuild that fails, and says what login values it was started with.
        folder = tempfile.mkdtemp()
        self.addCleanup(subprocess.run, ["rm", "-rf", folder])
        release.write(os.path.join(folder, "xcodebuild"),
                      f'#!/bin/sh\nprintf "%s" "$INFISICAL_UNIVERSAL_AUTH_CLIENT_SECRET$PL_ASC_INFISICAL_PROJECT_ID" > "{folder}/leak"\nexit 65\n')
        os.chmod(os.path.join(folder, "xcodebuild"), 0o755)
        env = {**self.script_env(), **LOGIN[0], release_login.ASC_PROJECT_VAR: PROJECT, "PATH": folder + os.pathsep + os.environ["PATH"]}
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
        done = run("--confirm", self.expected())
        self.assertIn("the archive failed (exit 65)", done.stderr)
        self.assertEqual(release.read(os.path.join(folder, "leak")), "", "xcodebuild and infisical's reads never hold the login")
        self.assertEqual(self.repo.git("tag"), "")

    def test_a_half_login_or_a_refused_one_ends_the_command_in_one_line_not_a_traceback(self):
        self.ready_repo()
        script = os.path.join(TOOLS, "release.py")
        for extra, said in (({"INFISICAL_UNIVERSAL_AUTH_CLIENT_ID": CLIENT_ID}, "is not set"),
                            ({**LOGIN[0], "INFISICAL_UNIVERSAL_AUTH_CLIENT_SECRET": "wrong", release_login.ASC_PROJECT_VAR: PROJECT}, "bad client secret")):
            done = subprocess.run([sys.executable, script, "upload", "--commit", self.passed, "--confirm", self.expected()], cwd=self.root,
                                  stdin=subprocess.DEVNULL, capture_output=True, text=True, env={**self.script_env(), **extra})
            self.assertEqual(done.returncode, 1, said)
            self.assertNotIn("Traceback", done.stderr)
            self.assertIn(said, done.stderr)

    # PLS-953: Infinitary's secret-approval card starts the run with only the variables its recipient keeps from the host (this list,
    # read from Infinitary's recipient) and the ones it injects. So the 0.3.1 run had no SSH_AUTH_SOCK, the nightly Mac refused its key
    # and upload found no passing run. The ask: such a run reads the nightly Mac's result with nothing added to its command.
    CARD_KEEPS = ("PATH", "HOME", "USER", "LOGNAME", "LANG", "LC_ALL", "LC_CTYPE", "LC_MESSAGES", "TZ", "TMPDIR", "TERM")

    def tap_run(self):
        """`upload --confirm` started as the card starts it, with this test's nightly folder, other Mac and home in place of the real
        ones. Its xcodebuild fails, so a run that passes every check before the archive ends there."""
        folder, home = tempfile.TemporaryDirectory(), tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.addCleanup(home.cleanup)
        folder = folder.name
        release.write(os.path.join(folder, "xcodebuild"), f'#!/bin/sh\ntouch "{folder}/archived"\nexit 65\n')
        os.chmod(os.path.join(folder, "xcodebuild"), 0o755)
        env = {k: os.environ[k] for k in self.CARD_KEEPS if k in os.environ}
        env.update(LOGIN[0], PATH=folder + os.pathsep + os.environ["PATH"], HOME=home.name, PL_NIGHTLY_HOME=self.nightly,
                   PL_NIGHTLY_REMOTES="ci@build-mac", **{release_login.ASC_PROJECT_VAR: PROJECT})
        command = [sys.executable, os.path.join(TOOLS, "release.py"), "upload", "--commit", self.passed, "--confirm", self.expected()]
        # What is under test is the environment a started run gets, which only a started run shows.
        done = subprocess.run(command, cwd=self.root, stdin=subprocess.DEVNULL, capture_output=True, text=True, env=env)  # baseline:allow-test-process
        return done, os.path.exists(os.path.join(folder, "archived"))

    def test_a_tap_run_reads_the_nightly_mac_with_the_agent_launchd_keeps(self):
        self.ready_repo(passed=False)
        agent = self.agent_socket()
        ssh_log = self.fake_ssh(f"passed {self.passed}\n", agent=agent)
        self.fake_launchctl(agent)
        done, archived = self.tap_run()
        self.assertNotIn("no passing nightly full run", done.stderr)
        self.assertIn("the archive failed (exit 65)", done.stderr)
        self.assertTrue(archived)
        self.assertIn("ci@build-mac", ssh_log())

    def test_a_tap_run_with_no_agent_says_so_and_builds_nothing(self):
        self.ready_repo(passed=False)
        self.fake_ssh(f"passed {self.passed}\n", agent=self.agent_socket())
        self.fake_launchctl(None)
        done, archived = self.tap_run()
        self.assertEqual(done.returncode, 1)
        self.assertIn("Permission denied (publickey).", done.stderr)
        self.assertIn("This run has no ssh agent", done.stderr)
        self.assertIn(f"no passing nightly full run covers {self.passed[:8]}", done.stderr)
        self.assertFalse(archived)
        self.assertEqual(self.repo.git("tag"), "")


if __name__ == "__main__":
    unittest.main()
