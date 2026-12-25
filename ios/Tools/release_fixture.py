"""The shared fixture of test_release.py, test_release_changelog.py and test_release_login.py: a throwaway repository with a stand-in shaped like the Xcode project's version lines, and stand-ins for
Infisical, ssh, xcodebuild and the nightly run, so no test reads a real secret, reaches another Mac or builds the real app."""

import os
import plistlib
import shlex
import shutil
import socket
import subprocess
import sys
import tempfile
import unittest
from unittest import mock

import release

TOOLS = os.path.dirname(os.path.abspath(release.__file__))
# Stand-in ids shaped like the real ones (a Google iOS client id, a 32-character Spotify client id, a TelemetryDeck app id, which is a
# UUID); no real id is read.
FAKE_IDS = {"GOOGLE_IOS_CLIENT_ID": "123456789012-abcdefghijklmnopqrstuvwxyz012345.apps.googleusercontent.com",
            "SPOTIFY_CLIENT_ID": "0123456789abcdef0123456789abcdef",
            "TELEMETRYDECK_APP_ID": "0A1B2C3D-4E5F-4A6B-8C7D-9E0F1A2B3C4D"}
# Each local file a writer makes, the build setting it holds and the Info.plist key Xcode fills from it (ios/Config, ios/Info.plist).
CONFIGS = (("Google.local.xcconfig", "PL_GOOGLE_CLIENT_ID", "PLGoogleClientID"),
           ("Spotify.local.xcconfig", "PL_SPOTIFY_CLIENT_ID", "PLSpotifyClientID"),
           ("TelemetryDeck.local.xcconfig", "PL_TELEMETRYDECK_APP_ID", "PLTelemetryDeckAppID"))

PBX = """\
\t\t\tbuildSettings = {
\t\t\t\tMARKETING_VERSION = 0.1.0;
\t\t\t\tCURRENT_PROJECT_VERSION = 1;
\t\t\t};
\t\t\t\tMARKETING_VERSION = 0.1.0;
\t\t\t\tCURRENT_PROJECT_VERSION = 1;
"""
SUBJECTS = [
    "feat(account): start over, sign out and delete with keep-or-erase choices",
    "fix(install): write the Google and Spotify client ids into device builds",
    "feat(design): use the updated Praise Lineup logo in the app and design system",
    "refactor: point the app at the PraiseLineup test server and remove the last old names",
    "fix(gate): refuse hook writes whose variable command name sits behind a wrapper",
    "fix(tuner): fix the tuner",
    "docs: name the backend and repo folder praiselineup in the tech spec",
    "feat!: drop the old sign-in",
]


class Repo:
    def __init__(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.root = self.tmp.name
        self.git("init", "-q", "-b", "main")
        self.git("config", "user.email", "t@example.com")
        self.git("config", "user.name", "T")
        self.write(release.PBXPROJ, PBX)
        # The real writers and the real ignore list, so the ids land where the build reads them and leave the working copy clean.
        for rel in ("ios/Tools/write_google_config.sh", "ios/Tools/write_spotify_config.sh", "ios/Tools/write_telemetrydeck_config.sh",
                    "ios/Tools/infisical_id.sh", "ios/.gitignore"):
            os.makedirs(os.path.dirname(os.path.join(self.root, rel)), exist_ok=True)
            shutil.copy2(os.path.join(os.path.dirname(os.path.dirname(TOOLS)), rel), os.path.join(self.root, rel))
        self.write("ios/Config/Google.xcconfig", "// tracked, so the folder exists in a clone\n")
        self.commit("chore: start")

    def git(self, *a):
        return subprocess.run(["git", *a], cwd=self.root, capture_output=True, text=True, check=True).stdout

    def commit(self, subject):
        self.git("add", "-A")
        self.git("commit", "-q", "--allow-empty", "-m", subject)

    def write(self, rel, text):
        path = os.path.join(self.root, rel)
        os.makedirs(os.path.dirname(path), exist_ok=True)
        with open(path, "w") as f:
            f.write(text)


class ReleaseCase(unittest.TestCase):
    def setUp(self):
        # A shell's own git settings, such as an address rewrite (url.<base>.insteadOf), change what git says origin is,
        # and they come from its config files as well as its environment.
        environment = mock.patch.dict(os.environ, {"GIT_CONFIG_GLOBAL": os.devnull, "GIT_CONFIG_NOSYSTEM": "1"})
        environment.start()
        self.addCleanup(environment.stop)
        for handed in ("GIT_CONFIG_PARAMETERS", "GIT_CONFIG_COUNT"):
            os.environ.pop(handed, None)
        self.repo = Repo()
        self.addCleanup(self.repo.tmp.cleanup)
        # Its own temporary folder, so an upload's key cleanup never reaches a real upload's folder or another test run's.
        scratch = tempfile.TemporaryDirectory()
        self.addCleanup(scratch.cleanup)
        self.scratch = scratch.name
        old_tempdir, old_tmpdir = tempfile.tempdir, os.environ.get("TMPDIR")
        tempfile.tempdir = os.environ["TMPDIR"] = self.scratch

        def restore_temp():
            tempfile.tempdir = old_tempdir
            os.environ.pop("TMPDIR", None) if old_tmpdir is None else os.environ.__setitem__("TMPDIR", old_tmpdir)
        self.addCleanup(restore_temp)
        nightly = tempfile.TemporaryDirectory()
        self.addCleanup(nightly.cleanup)
        self.nightly = nightly.name
        os.makedirs(os.path.join(self.nightly, "runs"))
        self.root = self.repo.root
        self.infisical = self.fake_infisical(FAKE_IDS)

    def fake_infisical(self, answers):
        """A stand-in `infisical` first on PATH, so no test reads the real Infisical. It answers `secrets get <KEY>` with the value in
        `answers` (an empty one too), and fails like a signed-out Infisical for a key it lacks. Returns the folder of its answers."""
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        known = os.path.join(folder.name, "answers")
        os.makedirs(known)
        for key, value in answers.items():
            with open(os.path.join(known, key), "w") as f:
                f.write(value + "\n")
        script = os.path.join(folder.name, "infisical")
        with open(script, "w") as f:
            f.write(f'#!/bin/sh\nfor a in "$@"; do [ -f "{known}/$a" ] && exec cat "{known}/$a"; done\n'
                    'echo "stand-in infisical: not signed in" >&2\nexit 1\n')
        os.chmod(script, 0o755)
        old = os.environ["PATH"]
        os.environ["PATH"] = folder.name + os.pathsep + old
        self.addCleanup(os.environ.__setitem__, "PATH", old)
        return known

    def fake_ssh(self, output, code=0, home=None, shell="sh", agent=None):
        """A stand-in `ssh` first on PATH that records its arguments. With `home` it runs the remote command in `shell` with that
        HOME, as the other Mac would; without, it prints `output` and exits `code`. With `agent`, it logs in only when SSH_AUTH_SOCK
        names that socket, as for a key with a passphrase, and otherwise refuses as ssh did in the 0.3.1 one-tap upload. Everything it
        needs is in its own folder, so it answers the same in a run started with no variables of this process."""
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        log = os.path.join(folder.name, "calls")
        out = os.path.join(folder.name, "out")
        with open(out, "w") as f:
            f.write(output)
        script = os.path.join(folder.name, "ssh")
        with open(script, "w") as f:
            f.write(f'#!/bin/sh\necho "$@" >> "{log}"\n')
            if agent:
                f.write(f'[ "$SSH_AUTH_SOCK" = {shlex.quote(agent)} ] || {{ echo "Permission denied (publickey)." >&2; exit 255; }}\n')
            if home:
                f.write(f'for last; do :; done; HOME={shlex.quote(home)} exec {shlex.quote(shell)} -c "$last"\n')
            f.write(f'cat "{out}"\nprintf "no route" >&2\nexit {code}\n')
        os.chmod(script, 0o755)
        self.first_on_path(folder.name)
        return self.reader(log)

    def fake_launchctl(self, agent):
        """A stand-in `launchctl` first on PATH: `getenv SSH_AUTH_SOCK` prints `agent`, the socket launchd keeps for the login session,
        or nothing when `agent` is None, as launchctl does for a variable it does not hold. Returns a reader of its calls."""
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        log = os.path.join(folder.name, "calls")
        script = os.path.join(folder.name, "launchctl")
        with open(script, "w") as f:
            f.write(f'#!/bin/sh\necho "$@" >> "{log}"\n')
            if agent:
                f.write(f'[ "$*" = "getenv SSH_AUTH_SOCK" ] && echo {shlex.quote(agent)}\n')
            f.write("exit 0\n")
        os.chmod(script, 0o755)
        self.first_on_path(folder.name)
        return self.reader(log)

    def agent_socket(self):
        """A listening Unix socket in this test's temporary folder, standing in for the ssh agent's."""
        folder = tempfile.TemporaryDirectory()  # under the test's own TMPDIR, inside the 104 bytes a socket path may hold
        self.addCleanup(folder.cleanup)
        server = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
        self.addCleanup(server.close)
        path = os.path.join(folder.name, "agent")
        server.bind(path)
        server.listen(1)
        return path

    def first_on_path(self, folder):
        old = os.environ["PATH"]
        os.environ["PATH"] = folder + os.pathsep + old
        self.addCleanup(os.environ.__setitem__, "PATH", old)

    @staticmethod
    def reader(log):
        def calls_made():
            if not os.path.exists(log):
                return ""
            with open(log) as f:
                return f.read()
        return calls_made

    def other_mac_home(self, *results):
        """A throwaway HOME laid out like the other Mac's, one run folder per result line."""
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        runs = os.path.join(folder.name, "Library", "Application Support", "PraiseLineup", "nightly", "runs")
        os.makedirs(runs)
        for n, line in enumerate(results):
            os.makedirs(os.path.join(runs, f"2026-12-01-02300{n}"))
            with open(os.path.join(runs, f"2026-12-01-02300{n}", "result"), "w") as f:
                f.write(line + "\n")
        return folder.name

    def ready_repo(self, passed=True, notes=True):
        """A repository whose newest commit builds toward 0.2.0 and holds its What's New text (unless `notes` is false), which the
        nightly run passed (unless `passed` is false), with a bare origin that has main. self.passed names that commit."""
        self.repo.write(release.PBXPROJ, release.with_version(PBX, "0.2.0", "0"))
        if notes:
            self.repo.write("docs/release-notes/0.2.0/en.txt", "New.\n")
            self.repo.write("docs/release-notes/0.2.0/nl.txt", "Nieuw.\n")
        self.repo.commit("feat(lineups): something people notice")
        self.passed = self.repo.git("rev-parse", "HEAD").strip()
        if passed:
            self.pass_nightly()
        origin = tempfile.TemporaryDirectory()
        self.addCleanup(origin.cleanup)
        subprocess.run(["git", "init", "-q", "--bare", origin.name], check=True)
        self.repo.git("remote", "add", "origin", origin.name)
        self.repo.git("push", "-q", "origin", "main")
        return origin.name

    def origin_tags(self, origin):
        return subprocess.run(["git", "--git-dir", origin, "tag"], capture_output=True, text=True).stdout.split()

    def fake_xcodebuild(self, archive_code=0, export_code=0, export_out="** EXPORT SUCCEEDED **\nUpload succeeded\n", left_out=()):
        """A stand-in xcodebuild. Its archive holds the app's Info.plist filled as Xcode fills it: each client id key takes the value of
        its ios/Config/*.local.xcconfig, and is empty when the file is missing or the key is in `left_out`, a build that does not read it.
        `self.seen` keeps what the folder the archive ran in held at that moment."""
        calls = []
        archives = tempfile.TemporaryDirectory()
        self.addCleanup(archives.cleanup)
        self.archives = archives.name
        self.seen = None

        def runner(cmd, cwd):
            calls.append(cmd)
            if "archive" in cmd:
                files = sorted(os.path.relpath(os.path.join(d, f), cwd) for d, dirs, names in os.walk(cwd)
                               if ".git" not in os.path.relpath(d, cwd).split(os.sep) for f in names)
                self.seen = {"cwd": cwd, "version": release.read_version(cwd), "files": files,
                             "head": subprocess.run(["git", "rev-parse", "HEAD"], cwd=cwd, capture_output=True, text=True).stdout.strip(),
                             "status": subprocess.run(["git", "status", "--porcelain"], cwd=cwd, capture_output=True, text=True).stdout,
                             "derived": cmd[cmd.index("-derivedDataPath") + 1]}
                app = os.path.join(cmd[cmd.index("-archivePath") + 1], "Products", "Applications", "PraiseLineup.app")
                os.makedirs(app, exist_ok=True)
                info = {"CFBundleIdentifier": "com.rojcarranza.praiselineup"}
                for file, setting, key in CONFIGS:
                    path = os.path.join(cwd, "ios", "Config", file)
                    value = ""
                    if key not in left_out and os.path.exists(path):
                        value = release.read(path).split(f"{setting} = ", 1)[1].strip()
                    info[key] = value
                with open(os.path.join(app, "Info.plist"), "wb") as f:
                    plistlib.dump(info, f, fmt=plistlib.FMT_BINARY)
                return archive_code, ""
            return export_code, export_out
        return calls, runner

    def archived_ids(self, calls):
        with open(os.path.join(calls[0][calls[0].index("-archivePath") + 1], release.ARCHIVED_INFO), "rb") as f:
            info = plistlib.load(f)
        return {key: info[key] for _, _, key in CONFIGS}

    def upload(self, release_too, confirm, runner, **kw):
        kw.setdefault("nightly_home", self.nightly)
        kw.setdefault("nightly_remotes", [])  # never the environment's: a test must not ssh to a real Mac
        commit, version = kw.pop("commit", self.passed), kw.pop("version", None)
        return release.cmd_upload(self.root, commit, version, release_too, confirm, runner, archives=self.archives, **kw)

    def pass_nightly(self, commit=None, status="passed"):
        commit = commit or self.repo.git("rev-parse", "HEAD").strip()
        run = os.path.join(self.nightly, "runs", f"2026-12-01-02300{len(os.listdir(os.path.join(self.nightly, 'runs')))}")
        os.makedirs(run)
        with open(os.path.join(run, "result"), "w") as f:
            f.write(f"{status} {commit}\n")
        return commit

    def assert_nothing_built(self, calls, msg=None):
        self.assertEqual((calls, self.repo.git("tag")), ([], ""), msg)

    def status_for(self, version):
        script = os.path.join(TOOLS, "release.py")
        return subprocess.run([sys.executable, script, "status", version], cwd=self.root, capture_output=True, text=True, env=self.script_env())

    def script_env(self):
        """The environment for release.py run as its own process: this test's nightly folder, and no other Mac to ssh to."""
        return {**os.environ, "PL_NIGHTLY_REMOTES": "", "PL_NIGHTLY_HOME": self.nightly}
