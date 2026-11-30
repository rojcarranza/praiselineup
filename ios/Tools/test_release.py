#!/usr/bin/env python3
"""Tests for ios/Tools/release.py (PLS-311 plan A, task 2; PLS-813 part 2, release the passed commit itself).

Intent (PLS-311, the captain's words: "how about the plan for Production application release, versioning, change log
and infrastructure for production?"): the app carries a real version and a build number that only rises, a change log
drafted from commit subjects, What's New text in English and Dutch, and release tags. The fixtures are throwaway git
repositories with the Xcode project's real version lines and this project's real commit subjects.
Run with: python3 ios/Tools/test_release.py
"""

import contextlib
import glob
import io
import os
import plistlib
import shutil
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


class ReleaseTests(unittest.TestCase):
    def setUp(self):
        self.repo = Repo()
        self.addCleanup(self.repo.tmp.cleanup)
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

    def test_whats_new_needs_english_and_dutch_within_the_store_limit(self):
        self.assertEqual(len(release.check_notes(self.root, "1.0.0")), 2)
        self.repo.write("docs/release-notes/1.0.0/en.txt", "New: lineups.\n")
        self.repo.write("docs/release-notes/1.0.0/nl.txt", "x" * 4001)
        problems = release.check_notes(self.root, "1.0.0")
        self.assertEqual(len(problems), 1)
        self.assertIn("nl.txt is 4001 characters", problems[0])
        self.repo.write("docs/release-notes/1.0.0/nl.txt", "Nieuw: lineups.\n")
        self.assertEqual(release.check_notes(self.root, "1.0.0"), [])

    # PLS-822 (the captain chose "Switched off, on later (dark launch)"): every upload is a technical release, so the build's switches
    # are named before the yes and in the tag, and a switch App Review is not told about stops the upload.
    SWITCH_SOURCES = {
        "ios/PraiseLineup/Listen/ChordTimingMachine.swift": 'struct ChordTimingMachine: Equatable {\n    static let switchKey = "chord-timing"\n}\n',
        "ios/PraiseLineup/Domain/LibraryHome.swift": 'enum LibraryHome {\n    static let switchKey = "library-home"\n    static let releaseEnabled = false\n}\n',
        "ios/PraiseLineup/Purchase/Payments.swift": 'enum Payments {\n    /// A later release sets releaseEnabled to true.\n    static let releaseEnabled = false\n}\n',
    }
    ALL_NOTES = "# Notes for Review\n\nIntro.\n\n## chord-timing\n\nTimes songs.\n\n## library-home\n\nLibraries first.\n\n## `LibraryHome.releaseEnabled`\n\nOff.\n\n## Payments.releaseEnabled\n\nNothing to buy.\n"
    EXPECTED_SWITCHES = [("LibraryHome.releaseEnabled", "build-time off"), ("Payments.releaseEnabled", "build-time off"),
                         ("chord-timing", "remote"), ("library-home", "remote")]

    def with_switches(self, notes):
        for rel, text in self.SWITCH_SOURCES.items():
            self.repo.write(rel, text)
        if notes is not None:
            self.repo.write(release.REVIEW_NOTES, notes)

    def test_the_build_lists_its_remote_and_build_time_switches(self):
        self.with_switches(None)
        self.assertEqual(release.build_switches(self.root), self.EXPECTED_SWITCHES)
        self.repo.write("ios/PraiseLineup/Purchase/Payments.swift", "enum Payments {\n    static let releaseEnabled = true\n}\n")
        self.assertIn(("Payments.releaseEnabled", "build-time on"), release.build_switches(self.root))
        self.repo.commit("feat: payments on")
        self.assertEqual(release.build_switches(self.root, "HEAD"), release.build_switches(self.root))

    def test_notes_check_refuses_a_switch_without_review_notes(self):
        self.assertEqual(release.check_review_notes(self.root, []), [], "no switch, no notes needed")
        self.with_switches(None)
        self.assertIn("is missing", release.check_review_notes(self.root, release.build_switches(self.root))[0])
        self.repo.write(release.REVIEW_NOTES, self.ALL_NOTES.replace("## chord-timing\n\nTimes songs.\n\n", "## chord-timing\n\n")
                        .replace("## library-home\n\nLibraries first.\n\n", ""))
        problems = release.check_review_notes(self.root, release.build_switches(self.root))
        self.assertEqual(len(problems), 2)
        self.assertIn("chord-timing", problems[0] if "chord-timing" in problems[0] else problems[1])
        self.assertTrue(any("library-home (remote)" in p for p in problems))
        self.repo.write(release.REVIEW_NOTES, self.ALL_NOTES)
        self.assertEqual(release.check_review_notes(self.root, release.build_switches(self.root)), [])

    def test_notes_check_command_fails_on_a_switch_without_notes(self):
        self.with_switches(self.ALL_NOTES.replace("## chord-timing\n\nTimes songs.\n\n", ""))
        cwd = os.getcwd()
        os.chdir(self.root)
        self.addCleanup(os.chdir, cwd)
        err, out = io.StringIO(), io.StringIO()
        with contextlib.redirect_stderr(err), contextlib.redirect_stdout(out):
            self.assertEqual(release.main(["notes-check", "1.0.0"]), 1)
        self.assertIn("has no text for the switch chord-timing", err.getvalue())

    def test_upload_names_the_switches_before_the_yes_and_in_the_tag(self):
        self.with_switches(self.ALL_NOTES)
        self.ready_repo()
        calls, runner = self.fake_xcodebuild()
        said = io.StringIO()
        with contextlib.redirect_stdout(said):
            self.upload(False, lambda v, b, c: said.write("<yes asked>") or True, runner)
        text = said.getvalue()
        self.assertLess(text.index("chord-timing (remote)"), text.index("<yes asked>"))
        self.assertIn("Payments.releaseEnabled (build-time off)", text)
        message = self.repo.git("tag", "-n1", "v0.2.0-b1.1")
        self.assertIn("switches: " + release.describe_switches(self.EXPECTED_SWITCHES), message)

    def test_upload_refuses_a_switch_without_review_notes_before_anything_is_built(self):
        self.with_switches(self.ALL_NOTES.replace("## chord-timing\n\nTimes songs.\n\n", ""))
        self.ready_repo()
        calls, runner = self.fake_xcodebuild()
        asked = []
        with self.assertRaises(release.ReleaseError) as caught:
            self.upload(False, lambda v, b, c: asked.append(1) or True, runner)
        self.assertIn("chord-timing", str(caught.exception))
        self.assertEqual(asked, [])
        self.assert_nothing_built(calls)

    def fake_ssh(self, output, code=0, home=None, shell="sh"):
        """A stand-in `ssh` first on PATH that records its arguments. With `home` it runs the remote command in `shell` with that
        HOME, as the other Mac would; without, it prints `output` and exits `code`."""
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        log = os.path.join(folder.name, "calls")
        script = os.path.join(folder.name, "ssh")
        with open(script, "w") as f:
            f.write(f'#!/bin/sh\necho "$@" >> "{log}"\n'
                    'if [ -n "$FAKE_HOME" ]; then for last; do :; done; HOME=$FAKE_HOME exec $FAKE_SHELL -c "$last"; fi\n'
                    f'printf %s "$OUT"\nprintf "no route" >&2\nexit {code}\n')
        os.chmod(script, 0o755)
        env = {"PATH": folder.name + os.pathsep + os.environ["PATH"], "OUT": output, "FAKE_SHELL": shell}
        if home:
            env["FAKE_HOME"] = home
        old = {k: os.environ.get(k) for k in (*env, "FAKE_HOME")}
        os.environ.pop("FAKE_HOME", None)
        os.environ.update(env)

        def restore():
            for k, v in old.items():
                os.environ.pop(k, None) if v is None else os.environ.__setitem__(k, v)
        self.addCleanup(restore)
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
        self.repo.write(release.PBXPROJ, release.with_version(PBX, "0.2.0", "1"))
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

    # PLS-813 part 2: the tested commit is the one that ships. The build is made in a clean clone of it, with the version, the build
    # number and the ids stamped there only, so main keeps moving and no release commit is needed.
    def test_the_build_is_a_clean_clone_of_the_passed_commit_stamped_there_only(self):
        origin = self.ready_repo()
        self.repo.write("ios/PraiseLineup/App.swift", "// merged after the nightly run\n")
        self.repo.commit("feat: something merged after the passed run")
        self.repo.write("scratch.txt", "an uncommitted edit\n")
        calls, runner = self.fake_xcodebuild()
        self.assertEqual(self.upload(False, lambda v, b, c: True, runner), ["v0.2.0-b1.1"])
        seen = self.seen
        self.assertEqual(seen["head"], self.passed)
        self.assertNotEqual(os.path.realpath(seen["cwd"]), os.path.realpath(self.root))
        self.assertEqual(seen["version"], ("0.2.0", "1.1"))
        self.assertEqual(seen["derived"], os.path.join(os.path.dirname(seen["cwd"]), "derived"), "derived data lives in the work folder")
        self.assertFalse(os.path.exists(seen["derived"]), "and goes with it")
        self.assertNotIn("ios/PraiseLineup/App.swift", seen["files"], "a later commit is not in the build")
        self.assertNotIn("scratch.txt", seen["files"], "an uncommitted file is not in the build")
        self.assertEqual(seen["status"].split(), ["M", release.PBXPROJ], "the stamp is the clone's only change")
        self.assertFalse(os.path.exists(seen["cwd"]), "the clone is removed when the command ends")
        # The working copy is as it was: its version, its edits, its branch, no ids.
        self.assertEqual(release.read_version(self.root), ("0.2.0", "1"))
        self.assertEqual(self.repo.git("status", "--porcelain").split(), ["??", "scratch.txt"])
        self.assertEqual(self.repo.git("rev-parse", "--abbrev-ref", "HEAD").strip(), "main")
        for file, _, _ in CONFIGS:
            self.assertFalse(os.path.exists(os.path.join(self.root, "ios", "Config", file)))
        self.assertEqual(self.origin_tags(origin), ["v0.2.0-b1.1"])

    def test_upload_tags_the_passed_commit_and_pushes_only_after_upload_succeeded(self):
        origin = self.ready_repo()
        self.repo.commit("feat: a newer commit")
        calls, runner = self.fake_xcodebuild()
        tags = self.upload(True, lambda v, b, c: True, runner)
        self.assertEqual(tags, ["v0.2.0-b1.1", "v0.2.0"])
        for tag in tags:
            self.assertEqual(self.repo.git("rev-parse", f"{tag}^{{commit}}").strip(), self.passed)
            self.assertNotEqual(self.repo.git("rev-parse", "HEAD").strip(), self.passed)
        self.assertEqual([c[1] for c in calls], ["archive", "-exportArchive"])
        self.assertIn(release.EXPORT_OPTIONS, calls[1])
        archive = calls[0][calls[0].index("-archivePath") + 1]
        self.assertEqual(os.path.dirname(os.path.dirname(archive)), self.archives)
        self.assertEqual(os.path.basename(archive), "PraiseLineup 0.2.0 (1.1).xcarchive")
        self.assertTrue(os.path.isdir(archive), "the archive with its dSYMs is kept for the Organizer")
        self.assertFalse(os.path.exists(calls[1][calls[1].index("-exportPath") + 1]), "the export folder is removed")
        for call in calls:  # automatic signing fetches the distribution profile only with this flag
            self.assertIn("-allowProvisioningUpdates", call)
        self.assertEqual(sorted(self.origin_tags(origin)), ["v0.2.0", "v0.2.0-b1.1"])
        for kw in ({}, {"build": "1.1"}):  # the App Store tag or the build number again is refused before anything is built
            with self.assertRaises(release.ReleaseError, msg=kw):
                self.upload(True, lambda v, b, c: True, runner, **kw)
        self.assertEqual(len(calls), 2)

    def test_upload_builds_only_the_commit_the_nightly_run_passed(self):
        # PLS-565 option B, piece 4, and PLS-813 part 2: a commit on top of a passed one, release files only or not, is not covered.
        self.ready_repo(passed=False)
        calls, runner = self.fake_xcodebuild()
        self.pass_nightly(status="failed")  # a failed run covers nothing
        for overrides in ({}, {"override": "hotfix"}):  # no run, no override typed: nothing is built
            with self.assertRaises(release.ReleaseError, msg=overrides) as raised:
                self.upload(False, lambda v, b, c: True, runner, **overrides)
            self.assertIn("nightly" if not overrides else "override", str(raised.exception))
        self.assert_nothing_built(calls)
        self.pass_nightly()
        self.repo.write("docs/release-notes/0.2.0/en.txt", "New, edited.\n")
        self.repo.commit("docs(release): edit the notes")  # on top of the passed commit
        self.repo.git("push", "-q", "origin", "main")
        with self.assertRaises(release.ReleaseError) as raised:
            self.upload(False, lambda v, b, c: True, runner, commit=self.repo.git("rev-parse", "HEAD").strip())
        self.assertIn("itself", str(raised.exception))
        self.assert_nothing_built(calls)
        self.upload(False, lambda v, b, c: True, runner)
        self.assertIn(self.passed[:8], self.repo.git("tag", "-n1", "v0.2.0-b1.1"))
        self.assertNotIn("override", self.repo.git("tag", "-n1", "v0.2.0-b1.1"))

    def test_upload_refuses_what_it_cannot_ship_and_builds_nothing(self):
        self.ready_repo()
        calls, runner = self.fake_xcodebuild()
        self.repo.git("checkout", "-q", "-b", "elsewhere")
        self.repo.commit("feat: not on main")
        elsewhere = self.pass_nightly()
        for why, kw, said in (
                ("a commit that is on no release branch of origin", {"commit": elsewhere}, "neither origin/main"),
                ("a commit that does not exist", {"commit": "0" * 40}, "not a commit"),
                ("a version other than the one the commit builds toward", {"version": "0.3.0"}, "builds toward 0.2.0, not 0.3.0"),
                ("a bad build number", {"build": "5"}, "not a build number")):
            with self.assertRaises(release.ReleaseError, msg=why) as raised:
                self.upload(False, lambda v, b, c: True, runner, **kw)
            self.assertIn(said, str(raised.exception), why)
        self.repo.git("tag", "-a", "v0.3.0-b9.1", self.passed, "-m", "x")  # a build tag names a version too
        with self.assertRaises(release.ReleaseError) as raised:  # a version below the one the commit already built
            self.upload(False, lambda v, b, c: True, runner)
        self.assertIn("below v0.3.0-b9.1", str(raised.exception))
        self.assertEqual(calls, [])

    def test_the_whats_new_text_is_read_from_the_newest_branch_not_the_passed_commit(self):
        # PLS-813: notes merge any time before, like any document, so a passed commit that predates them still uploads.
        self.ready_repo(notes=False)
        calls, runner = self.fake_xcodebuild()
        with self.assertRaises(release.ReleaseError) as raised:
            self.upload(False, lambda v, b, c: True, runner)
        self.assertIn("en.txt is missing", str(raised.exception))
        self.assertIn("origin/main", str(raised.exception))
        self.assert_nothing_built(calls)
        self.repo.write("docs/release-notes/0.2.0/en.txt", "New.\n")
        self.repo.write("docs/release-notes/0.2.0/nl.txt", "Nieuw.\n")
        self.repo.commit("docs(release): the 0.2.0 notes")
        self.repo.git("push", "-q", "origin", "main")
        self.repo.git("checkout", "-q", "--detach", self.passed)  # the working copy itself holds no notes either
        self.assertEqual(self.upload(False, lambda v, b, c: True, runner), ["v0.2.0-b1.1"])
        self.assertNotIn("docs/release-notes/0.2.0/en.txt", self.seen["files"], "the build is the passed commit, notes or not")

    def test_the_commit_defaults_to_the_newest_passed_commit_on_main_and_the_yes_names_it(self):
        self.ready_repo()
        self.repo.commit("feat: unpassed and newer")
        self.repo.git("push", "-q", "origin", "main")
        asked = []
        calls, runner = self.fake_xcodebuild()
        tags = release.cmd_upload(self.root, None, None, False, lambda v, b, c: asked.append((v, b, c)) or True, runner,
                                  archives=self.archives, nightly_home=self.nightly, nightly_remotes=[])
        self.assertEqual(tags, ["v0.2.0-b1.1"])
        self.assertEqual(self.repo.git("rev-parse", "v0.2.0-b1.1^{commit}").strip(), self.passed)
        self.assertEqual(asked, [("0.2.0", "1.1", f"{self.passed[:8]} feat(lineups): something people notice")])
        self.pass_nightly(status="failed")
        os.remove(os.path.join(self.nightly, "runs", sorted(os.listdir(os.path.join(self.nightly, "runs")))[0], "result"))
        with self.assertRaises(release.ReleaseError) as raised:
            release.cmd_upload(self.root, None, None, False, lambda v, b, c: True, runner, archives=self.archives,
                               nightly_home=self.nightly, nightly_remotes=[])
        self.assertIn("no commit on origin/main has a passing", str(raised.exception))

    def test_bump_sets_only_the_version_and_refuses_a_version_a_tag_already_passed(self):
        self.ready_repo()
        self.repo.git("tag", "-a", "v0.2.0-b3.1", self.passed, "-m", "x")
        self.assertIn("0.2.0 -> 0.3.0", release.cmd_bump(self.root, "0.3.0"))
        self.assertEqual(release.read_version(self.root), ("0.3.0", "1"), "the build number is not touched")
        self.repo.git("checkout", "-q", "--", release.PBXPROJ)
        for bad, said in (("0.2.0", "already holds"), ("0.1.9", "not above v0.2.0-b3.1"), ("1.0", "not a version")):
            with self.assertRaises(release.ReleaseError, msg=bad) as raised:
                release.cmd_bump(self.root, bad)
            self.assertIn(said, str(raised.exception), bad)
        self.assertEqual(release.read_version(self.root), ("0.2.0", "1"))

    def test_a_fix_to_a_released_build_comes_from_the_release_branch_of_its_version(self):
        origin = self.ready_repo()
        calls, runner = self.fake_xcodebuild()
        self.upload(True, lambda v, b, c: True, runner)
        self.repo.git("checkout", "-q", "-b", "release/0.2", "v0.2.0")
        self.repo.write("docs/release-notes/0.2.1/en.txt", "Fix.\n")
        self.repo.write("docs/release-notes/0.2.1/nl.txt", "Fix.\n")
        release.cmd_bump(self.root, "0.2.1")
        self.repo.commit("fix(lineups): a fix, with the version it builds toward")
        fix = self.pass_nightly()
        self.repo.git("push", "-q", "origin", "release/0.2")
        self.repo.git("checkout", "-q", "main")
        main_commit = self.passed
        with self.assertRaises(release.ReleaseError):  # a commit of main is not on release/0.2, and release/0.2 holds 0.2.Z only
            self.upload(False, lambda v, b, c: True, runner, commit=main_commit, version="0.2.1")
        self.assertEqual(self.upload(True, lambda v, b, c: True, runner, commit=fix), ["v0.2.1-b2.1", "v0.2.1"])
        self.assertEqual(self.repo.git("rev-parse", "v0.2.1^{commit}").strip(), fix)
        self.assertEqual(sorted(self.origin_tags(origin)), ["v0.2.0", "v0.2.0-b1.1", "v0.2.1", "v0.2.1-b2.1"])

    # PLS-851 part 2: a fix branch only when needed, made by the fleet after the captain's yes on a card.
    def shipped_0_2(self, *tags):
        """ready_repo plus the given tags on the passed commit, pushed to origin. Returns the bare origin's folder."""
        origin = self.ready_repo()
        for tag in tags:
            self.repo.git("tag", "-a", tag, self.passed, "-m", "x")
        self.repo.git("push", "-q", "origin", *[f"refs/tags/{t}" for t in tags])
        return origin

    def fake_github(self, origin, code=0):
        """A stand-in for `gh-axi api`: it records the call and, like GitHub, makes the branch in the bare origin."""
        calls = []

        def api(root, args):
            calls.append(args)
            if code == 0:
                ref = args[args.index("--raw-field") + 1].removeprefix("ref=")
                sha = args[-1].removeprefix("sha=")
                subprocess.run(["git", "--git-dir", origin, "update-ref", ref, sha], check=True)
            return code, "" if code == 0 else "HTTP 422"
        return calls, api

    def fix_branch(self, api, mm="0.2", **kw):
        with mock.patch.object(release, "github_pages", return_value="https://github.com/rojcarranza/praiselineup"):
            return release.cmd_fix_branch(self.root, mm, api=api, **kw)

    def test_fix_branch_is_made_at_the_newest_tag_of_the_version_line_and_fetched(self):
        origin = self.shipped_0_2("v0.2.0-b1.1")
        self.repo.commit("fix(tuner): a later commit on main")
        later = self.repo.git("rev-parse", "HEAD").strip()
        self.repo.git("tag", "-a", "v0.2.1-b2.1", later, "-m", "x")
        self.repo.git("push", "-q", "origin", "refs/tags/v0.2.1-b2.1")
        calls, api = self.fake_github(origin)
        self.assertIn("release/0.2 at v0.2.1-b2.1", self.fix_branch(api))
        self.assertEqual(calls, [["POST", "repos/rojcarranza/praiselineup/git/refs", "--raw-field", "ref=refs/heads/release/0.2",
                                  "--raw-field", f"sha={later}"]])
        self.assertEqual(self.repo.git("rev-parse", "origin/release/0.2").strip(), later)

    def test_fix_branch_starts_at_the_app_store_tag_and_a_testflight_upload_of_a_newer_line_does_not_stop_it(self):
        # PLS-851 part 2, the captain's choice: only a newer vX.Y.Z tag replaces a fix branch, and the branch starts at the App Store build.
        origin = self.shipped_0_2("v0.2.0-b1.1", "v0.2.0")
        self.repo.commit("fix(tuner): a later commit on main")
        later = self.repo.git("rev-parse", "HEAD").strip()
        for tag in ("v0.2.1-b2.1", "v0.3.0-b3.1"):  # a later TestFlight-only upload of 0.2, and an upload of the next line
            self.repo.git("tag", "-a", tag, later, "-m", "x")
        self.repo.git("push", "-q", "origin", "refs/tags/v0.2.1-b2.1", "refs/tags/v0.3.0-b3.1")
        calls, api = self.fake_github(origin)
        self.assertIn("release/0.2 at v0.2.0 ", self.fix_branch(api))
        self.assertEqual(calls[0][-1], f"sha={self.passed}")

    def test_fix_branch_reads_the_tags_origin_has_that_this_clone_lacks(self):
        origin = self.shipped_0_2("v0.2.0-b1.1", "v0.2.0")
        self.repo.commit("fix(tuner): a later commit on main")
        later = self.repo.git("rev-parse", "HEAD").strip()
        self.repo.git("tag", "-a", "v0.2.1", later, "-m", "x")
        self.repo.git("push", "-q", "origin", "refs/tags/v0.2.1")
        self.repo.git("tag", "-d", "v0.2.1")  # pushed from another clone: only origin holds it
        calls, api = self.fake_github(origin)
        self.assertIn("Would make release/0.2 at v0.2.1 ", self.fix_branch(api, dry_run=True))
        subprocess.run(["git", "--git-dir", origin, "tag", "-a", "v0.3.0", later, "-m", "x"], check=True)
        with self.assertRaisesRegex(release.ReleaseError, "0.3.0 has its App Store tag"):
            self.fix_branch(api)
        self.repo.git("remote", "set-url", "origin", os.path.join(origin, "missing"))
        with self.assertRaisesRegex(release.ReleaseError, "(?s)origin's tags could not be fetched.*nothing was made"):
            self.fix_branch(api)
        self.assertEqual(calls, [])

    def test_fix_branch_dry_run_makes_nothing(self):
        origin = self.shipped_0_2("v0.2.0-b1.1")
        calls, api = self.fake_github(origin)
        self.assertIn("Would make release/0.2 at v0.2.0-b1.1", self.fix_branch(api, dry_run=True))
        self.assertEqual(calls, [])

    def test_fix_branch_refuses_what_it_should_not_make_and_calls_nothing(self):
        origin = self.shipped_0_2("v0.2.0-b1.1")
        self.repo.git("tag", "-a", "v0.2.1-b2.1", self.passed, "-m", "x")  # a tag only this clone holds
        calls, api = self.fake_github(origin)
        for mm, why in (("0", "not a version line"), ("0.1", "no tag names a 0.1.Z"), ("0.2", "not on origin")):
            with self.assertRaisesRegex(release.ReleaseError, why, msg=mm):
                self.fix_branch(api, mm)
        self.repo.git("tag", "-d", "v0.2.1-b2.1")
        self.repo.git("tag", "-a", "v0.3.0", self.passed, "-m", "x")
        with self.assertRaisesRegex(release.ReleaseError, "0.3.0 has its App Store tag"):
            self.fix_branch(api)
        self.repo.git("tag", "-d", "v0.3.0")
        subprocess.run(["git", "--git-dir", origin, "update-ref", "refs/heads/release/0.2", self.passed], check=True)
        with self.assertRaisesRegex(release.ReleaseError, "release/0.2 already exists on origin"):
            self.fix_branch(api)
        self.assertEqual(calls, [])

    def test_fix_branch_says_why_when_github_refuses(self):
        origin = self.shipped_0_2("v0.2.0-b1.1")
        calls, api = self.fake_github(origin, code=1)
        with self.assertRaisesRegex(release.ReleaseError, "GitHub did not make release/0.2: HTTP 422"):
            self.fix_branch(api)
        self.assertEqual(len(calls), 1)

    def fix_branch_exists(self, origin, commit=None):
        subprocess.run(["git", "--git-dir", origin, "update-ref", "refs/heads/release/0.2", commit or self.passed], check=True)
        self.repo.git("fetch", "-q", "origin")

    def test_upload_from_main_refuses_a_version_whose_fix_branch_exists_and_names_the_next_minor(self):
        origin = self.shipped_0_2("v0.2.0-b1.1")
        release.cmd_bump(self.root, "0.2.1")
        self.repo.commit("fix(tuner): a fix on main")
        main_fix = self.pass_nightly()
        self.repo.git("push", "-q", "origin", "main")
        self.fix_branch_exists(origin)
        calls, runner = self.fake_xcodebuild()
        with self.assertRaisesRegex(release.ReleaseError, r"origin/release/0\.2 exists.*main ships 0\.3\.0.*fetch --prune"):
            self.upload(False, lambda v, b, c: True, runner, commit=main_fix)
        self.assertEqual((calls, self.repo.git("tag")), ([], "v0.2.0-b1.1\n"))
        release.cmd_bump(self.root, "0.3.0")
        self.repo.write("docs/release-notes/0.3.0/en.txt", "New.\n")
        self.repo.write("docs/release-notes/0.3.0/nl.txt", "Nieuw.\n")
        self.repo.commit("chore: the next minor")
        self.repo.git("push", "-q", "origin", "main")
        self.assertEqual(self.upload(False, lambda v, b, c: True, runner, commit=self.pass_nightly()), ["v0.3.0-b2.1"])

    def test_a_commit_on_neither_branch_gets_the_on_neither_refusal_while_the_fix_branch_exists(self):
        origin = self.shipped_0_2("v0.2.0-b1.1")
        self.fix_branch_exists(origin)
        self.repo.git("checkout", "-q", "-b", "inf/unmerged-fix")
        self.repo.commit("fix(tuner): a fix no branch of origin holds")
        calls, runner = self.fake_xcodebuild()
        with self.assertRaisesRegex(release.ReleaseError, "is on neither origin/main nor origin/release/0.2"):
            self.upload(False, lambda v, b, c: True, runner, commit=self.pass_nightly())
        self.assertEqual(calls, [])

    def test_a_fix_on_the_branch_cannot_reuse_a_version_main_uploaded_to_testflight(self):
        # 0.2.3 is on the App Store, main uploaded 0.2.4 to TestFlight, and the fix branch starts at the App Store build.
        origin = self.shipped_0_2("v0.2.3-b1.1", "v0.2.3")
        self.repo.commit("fix(tuner): main moves on")
        later = self.repo.git("rev-parse", "HEAD").strip()
        self.repo.git("tag", "-a", "v0.2.4-b2.1", later, "-m", "x")
        self.fix_branch_exists(origin, self.passed)
        self.repo.git("checkout", "-q", "-b", "inf/fix", "origin/release/0.2")
        with self.assertRaisesRegex(release.ReleaseError, "not above v0.2.4-b2.1"):
            release.cmd_bump(self.root, "0.2.4")
        self.assertIn("-> 0.2.5", release.cmd_bump(self.root, "0.2.5"))
        release.write_version(self.root, "0.2.4", "1")
        self.repo.commit("chore: a wrong bump that reuses main's version")
        wrong = self.pass_nightly()
        self.repo.git("push", "-q", "-f", "origin", "HEAD:refs/heads/release/0.2")
        self.repo.git("fetch", "-q", "origin")
        calls, runner = self.fake_xcodebuild()
        with self.assertRaisesRegex(release.ReleaseError, "not above v0.2.4-b2.1"):
            self.upload(False, lambda v, b, c: True, runner, commit=wrong)
        self.assertEqual(calls, [])

    def test_the_fix_branchs_own_commit_still_uploads_while_the_branch_exists(self):
        origin = self.shipped_0_2("v0.2.0-b1.1")
        self.fix_branch_exists(origin)  # the branch tip is also a commit of main, which must not stop a build from the branch
        calls, runner = self.fake_xcodebuild()
        self.assertEqual(self.upload(False, lambda v, b, c: True, runner), ["v0.2.0-b2.1"])

    def test_status_names_a_fix_branch_a_newer_version_replaced(self):
        origin = self.shipped_0_2("v0.2.0-b1.1")
        self.repo.git("remote", "set-url", "origin", origin)
        self.fix_branch_exists(origin)
        self.assertEqual(release.fix_branch_lines(self.root), ["fix branch release/0.2: in use (deleted on GitHub already? run git fetch --prune origin)"])
        self.repo.git("tag", "-a", "v0.3.1-b2.1", self.passed, "-m", "x")  # a TestFlight upload replaces nothing
        self.assertEqual(release.fix_branch_lines(self.root), ["fix branch release/0.2: in use (deleted on GitHub already? run git fetch --prune origin)"])
        self.repo.git("tag", "-a", "v0.3.1", self.passed, "-m", "x")
        self.assertEqual(release.fix_branch_lines(self.root), ["fix branch release/0.2: replaced by 0.3.1 from main; delete it (deleted on GitHub already? run git fetch --prune origin)"])
        self.assertEqual(release.fix_branch_lines(self.root, "0.3"), [])
        script = os.path.join(TOOLS, "release.py")
        self.repo.git("remote", "set-url", "origin", "git@github.com:rojcarranza/praiselineup.git")
        done = subprocess.run([sys.executable, script, "status"], cwd=self.root, capture_output=True, text=True, env=self.script_env())
        self.assertIn("fix branch release/0.2: replaced by 0.3.1 from main; delete it", done.stdout)
        self.assertIn("fix branch release/0.2: replaced", self.status_for("0.2.0").stdout)

    def test_status_with_no_fix_branch_says_nothing_about_one(self):
        self.shipped_0_2("v0.2.0-b1.1")
        self.assertEqual(release.fix_branch_lines(self.root), [])

    def test_the_next_build_counts_build_tags_from_any_branch_and_the_commits_own_number(self):
        # PLS-565 option B, piece 1: the upload number comes from the highest build tag, not from one branch.
        self.ready_repo()
        self.assertEqual(release.next_build(self.root, self.passed, None), "1.1")
        self.repo.git("tag", "-a", "v0.2.0-b4.1", self.passed, "-m", "x")  # an upload on another branch
        self.repo.git("tag", "-a", "v0.1.0-b352", self.passed, "-m", "x")  # a whole-number build tag is no upload number
        self.assertEqual(release.next_build(self.root, self.passed, None), "5.1")
        for wanted in ("4.1", "2.1", "5.2"):
            with self.assertRaises(release.ReleaseError, msg=wanted):
                release.next_build(self.root, self.passed, wanted)
        self.assertEqual(release.next_build(self.root, self.passed, "9.1"), "9.1")
        release.write_version(self.root, "0.2.0", "7.1")  # the number a commit holds counts too
        self.repo.commit("chore: checked-in number")
        self.assertEqual(release.next_build(self.root, self.repo.git("rev-parse", "HEAD").strip(), None), "8.1")

    def test_status_prints_the_same_next_build_upload_would_stamp(self):
        self.ready_repo()
        release.write_version(self.root, "0.2.0", "7.1")  # a checked-in number above every tag is a floor for the next build
        self.repo.commit("chore: floor")
        self.repo.git("tag", "-a", "v0.2.0-b4.1", self.passed, "-m", "x")
        script = os.path.join(TOOLS, "release.py")
        done = subprocess.run([sys.executable, script, "status"], cwd=self.root, capture_output=True, text=True, env=self.script_env())
        self.assertEqual(done.returncode, 0, done.stderr)
        self.assertIn("PraiseLineup 0.2.0 is the version checked in, with 7.1 as its build-number floor", done.stdout)
        self.assertIn("last build tag: v0.2.0-b4.1", done.stdout)
        self.assertIn("next build number: 8.1", done.stdout)

    def status_for(self, version):
        script = os.path.join(TOOLS, "release.py")
        return subprocess.run([sys.executable, script, "status", version], cwd=self.root, capture_output=True, text=True, env=self.script_env())

    def test_status_of_a_version_lists_its_tags_commits_subjects_and_github_pages(self):
        # PLS-851 part 1: "status 0.2.2" prints v0.2.2-b3.1, its short commit and both GitHub pages.
        self.repo.git("remote", "add", "origin", "git@github.com:rojcarranza/praiselineup.git")
        first = self.repo.git("rev-parse", "--short", "HEAD").strip()
        self.repo.git("tag", "-a", "v0.2.1-b2.1", "-m", "x")
        self.repo.commit("fix(tuner): fix the tuner")
        second = self.repo.git("rev-parse", "--short", "HEAD").strip()
        self.repo.git("tag", "-a", "v0.2.2-b3.1", "-m", "x")
        self.repo.git("tag", "-a", "v0.2.2", "-m", "x")
        done = self.status_for("0.2.2")
        self.assertEqual(done.returncode, 0, done.stderr)
        base = "https://github.com/rojcarranza/praiselineup"
        self.assertIn(f"v0.2.2-b3.1  {second}  fix(tuner): fix the tuner", done.stdout)
        self.assertIn(f"{base}/tree/v0.2.2-b3.1", done.stdout)
        self.assertIn(f"{base}/compare/v0.2.1-b2.1...v0.2.2-b3.1", done.stdout)
        self.assertIn(f"v0.2.2  {second}", done.stdout)
        self.assertNotIn("v0.2.1-b2.1  ", done.stdout)
        self.assertNotEqual(first, second)

    def test_status_of_a_version_nothing_was_uploaded_as_fails(self):
        self.repo.git("remote", "add", "origin", "https://github.com/rojcarranza/praiselineup.git")
        done = self.status_for("9.9.9")
        self.assertEqual(done.returncode, 1)
        self.assertIn("no tag names 9.9.9", done.stderr)

    def test_github_pages_read_ssh_and_https_origins(self):
        for url in ("git@github.com:rojcarranza/praiselineup.git", "https://github.com/rojcarranza/praiselineup"):
            self.repo.git("remote", "add", "origin", url)
            self.assertEqual(release.github_pages(self.root), "https://github.com/rojcarranza/praiselineup")
            self.repo.git("remote", "remove", "origin")

    def test_changelog_is_drafted_after_the_upload_from_the_commits_the_build_holds(self):
        # PLS-813 part 2: the change log follows the upload; commits merged after the uploaded commit are not in the build.
        self.repo.commit("feat: old thing")
        self.repo.git("tag", "-a", "v0.1.5", "-m", "x")
        for s in SUBJECTS:
            self.repo.commit(s)
        with self.assertRaises(release.ReleaseError) as raised:
            release.cmd_changelog(self.root, "0.2.0", "2026-12-01")
        self.assertIn("after the upload", str(raised.exception))
        self.repo.git("tag", "-a", "v0.2.0-b1.1", "-m", "x")
        self.repo.git("tag", "-a", "v0.2.0", "-m", "x")  # the App Store tag on the same build is no earlier release
        self.repo.commit("feat: merged after the upload")
        section = release.cmd_changelog(self.root, "0.2.0", "2026-12-01")
        self.assertIn("## [0.2.0] - 2026-12-01", section)
        self.assertIn("### Added\n\n- use the updated Praise Lineup logo in the app and design system\n- start over, sign out and delete with keep-or-erase choices\n", section)
        self.assertIn("### Fixed\n\n- fix the tuner", section)
        self.assertIn("### Changed (breaking)\n\n- drop the old sign-in", section)
        for left_out in ("tech spec", "test server", "wrapper", "Google and Spotify", "old thing", "after the upload"):
            self.assertNotIn(left_out, section)
        text = release.read(os.path.join(self.root, release.CHANGELOG))
        self.assertTrue(text.index("[Unreleased]") < text.index("[0.2.0]"))
        with self.assertRaises(release.ReleaseError):
            release.cmd_changelog(self.root, "0.2.0", "2026-12-01")

    def test_upload_does_not_need_a_change_log_section(self):
        self.ready_repo()
        self.assertFalse(os.path.exists(os.path.join(self.root, release.CHANGELOG)))
        calls, runner = self.fake_xcodebuild()
        self.assertEqual(self.upload(False, lambda v, b, c: True, runner), ["v0.2.0-b1.1"])

    def test_the_command_the_other_mac_runs_reads_its_result_files_in_sh_and_zsh(self):
        self.ready_repo(passed=False)
        head = self.repo.git("rev-parse", "HEAD").strip()
        for shell in ("sh", "/bin/zsh"):
            self.fake_ssh("", home=self.other_mac_home(f"failed {'1' * 40}", f"passed {head}"), shell=shell)
            self.assertEqual(release.remote_passed_commits("ci@build-mac"), [head], shell)
            self.assertIn(head, release.all_passed_commits(self.nightly, ["ci@build-mac"]), shell)
            self.fake_ssh("", home=self.other_mac_home(), shell=shell)  # no run yet: covers nothing, does not crash
            self.assertEqual(release.remote_passed_commits("ci@build-mac"), [], shell)

    def test_an_unreachable_mac_says_why_and_the_refusal_names_it(self):
        self.ready_repo(passed=False)
        self.fake_ssh("", 255)
        calls, runner = self.fake_xcodebuild()
        err = io.StringIO()
        with contextlib.redirect_stderr(err), self.assertRaises(release.ReleaseError) as raised:
            self.upload(False, lambda v, b, c: True, runner, nightly_remotes=["ci@build-mac"])
        self.assertIn("ssh exit 255", err.getvalue())
        self.assertIn("no route", err.getvalue())
        self.assertIn("ci@build-mac", str(raised.exception))

    def test_the_default_commit_reads_each_other_mac_once(self):
        self.ready_repo(passed=False)
        head = self.repo.git("rev-parse", "HEAD").strip()
        ssh_log = self.fake_ssh(f"passed {head}\n")
        calls, runner = self.fake_xcodebuild()
        tags = release.cmd_upload(self.root, None, None, False, lambda v, b, c: True, runner, archives=self.archives,
                                  nightly_home=self.nightly, nightly_remotes=["ci@build-mac"])
        self.assertEqual(tags, ["v0.2.0-b1.1"])
        self.assertEqual(self.repo.git("rev-parse", "v0.2.0-b1.1^{commit}").strip(), head)
        self.assertEqual(len(ssh_log().splitlines()), 1, ssh_log())

    def test_a_passed_nightly_run_on_another_mac_covers_the_upload(self):
        # The nightly may run on another Mac; upload must accept that Mac's `result`.
        self.ready_repo(passed=False)
        head = self.repo.git("rev-parse", "HEAD").strip()
        calls, runner = self.fake_xcodebuild()
        ssh_log = self.fake_ssh(f"failed {head}\npassed {head}\n")
        self.upload(False, lambda v, b, c: True, runner, nightly_remotes=["ci@build-mac"])
        self.assertIn(head[:8], self.repo.git("tag", "-n1", "v0.2.0-b1.1"))
        self.assertIn("ci@build-mac", ssh_log())
        self.assertIn("BatchMode=yes", ssh_log())

    def test_another_macs_result_that_does_not_pass_this_commit_covers_nothing(self):
        self.ready_repo(passed=False)
        head = self.repo.git("rev-parse", "HEAD").strip()
        other = "0" * 40  # not in this history
        for output, code in ((f"failed {head}\n", 0), (f"passed {other}\n", 0), (f"passed {head[:8]}\n", 0),
                             (f"passed --all {head}\n", 0), ("garbage\n", 0), ("", 255)):  # 255: ssh could not connect
            self.fake_ssh(output, code)
            self.assertNotIn(head, release.all_passed_commits(self.nightly, ["ci@build-mac"]), output)
        calls, runner = self.fake_xcodebuild()
        with self.assertRaises(release.ReleaseError):
            self.upload(False, lambda v, b, c: True, runner, nightly_remotes=["ci@build-mac"])
        self.assertEqual((calls, self.repo.git("tag")), ([], ""))

    def test_a_remote_that_is_not_a_plain_ssh_destination_is_never_run(self):
        self.ready_repo(passed=False)
        head = self.repo.git("rev-parse", "HEAD").strip()
        ssh_log = self.fake_ssh(f"passed {head}\n")
        for bad in ("-oProxyCommand=touch /tmp/x", "a b", "", "x;y"):
            self.assertNotIn(head, release.all_passed_commits(self.nightly, [bad]), bad)
        self.assertEqual(ssh_log(), "")

    def test_no_remotes_configured_runs_no_ssh(self):
        self.ready_repo(passed=False)
        head = self.repo.git("rev-parse", "HEAD").strip()
        ssh_log = self.fake_ssh(f"passed {head}\n")
        self.assertNotIn(head, release.all_passed_commits(self.nightly))
        self.assertNotIn(head, release.all_passed_commits(self.nightly, []))
        self.assertEqual(ssh_log(), "")

    def test_the_remotes_file_names_the_macs_to_read_and_the_environment_wins(self):
        # PLS-684: the Mac that cuts releases keeps the other Mac's address in the nightly folder, so no shell needs to export it.
        with open(os.path.join(self.nightly, "remotes"), "w") as f:
            f.write("# the Mac the nightly run is on\nci@build-mac\n\n  second@host  # trailing note\n")
        self.assertEqual(release.read_nightly_remotes(self.nightly, {}), ["ci@build-mac", "second@host"])
        self.assertEqual(release.read_nightly_remotes(self.nightly, {"PL_NIGHTLY_REMOTES": "env@mac"}), ["env@mac"])
        self.assertEqual(release.read_nightly_remotes(self.nightly, {"PL_NIGHTLY_REMOTES": ""}), [], "an empty variable is a choice of none")
        os.remove(os.path.join(self.nightly, "remotes"))
        self.assertEqual(release.read_nightly_remotes(self.nightly, {}), [], "no file reads nothing")
        # As release.py starts: its module reads the file in PL_NIGHTLY_HOME when PL_NIGHTLY_REMOTES is not set.
        with open(os.path.join(self.nightly, "remotes"), "w") as f:
            f.write("ci@build-mac\n")
        env = {k: v for k, v in os.environ.items() if k != "PL_NIGHTLY_REMOTES"}
        shown = subprocess.run([sys.executable, "-c", "import release; print(release.NIGHTLY_REMOTES)"], cwd=os.path.dirname(release.__file__),
                               env=dict(env, PL_NIGHTLY_HOME=self.nightly), capture_output=True, text=True, check=True).stdout.strip()
        self.assertEqual(shown, "['ci@build-mac']")

    def test_an_override_needs_the_typed_yes_and_goes_into_the_tag_message(self):
        self.ready_repo(passed=False)
        calls, runner = self.fake_xcodebuild()
        with self.assertRaises(release.ReleaseError):  # the captain declines the override
            self.upload(False, lambda v, b, c: True, runner, override="fix for the church", confirm_override=lambda c, r: False)
        self.assert_nothing_built(calls)
        self.upload(False, lambda v, b, c: True, runner, override="fix for the church", confirm_override=lambda c, r: True)
        message = self.repo.git("tag", "-n1", "v0.2.0-b1.1")
        self.assertIn("override by the captain", message)
        self.assertIn("fix for the church", message)

    # Issue #814: the 0.2.1 and 0.2.2 TestFlight builds carried empty Google and Spotify client ids, so testers had no Sign in with
    # Google and no in-app Spotify player. Issue #834: they carried an empty TelemetryDeck app id too, so they sent none of the
    # anonymous usage signals. Every build `upload` sends must carry all three ids from Infisical, and an archive with an empty id must
    # never be uploaded.
    def test_upload_writes_every_id_from_infisical_into_the_build(self):
        self.ready_repo()
        calls, runner = self.fake_xcodebuild()
        out, err = io.StringIO(), io.StringIO()
        with contextlib.redirect_stdout(out), contextlib.redirect_stderr(err):
            tags = self.upload(False, lambda v, b, c: True, runner)
        self.assertEqual(tags, ["v0.2.0-b1.1"])
        self.assertEqual(self.archived_ids(calls), {"PLGoogleClientID": FAKE_IDS["GOOGLE_IOS_CLIENT_ID"],
                                                    "PLSpotifyClientID": FAKE_IDS["SPOTIFY_CLIENT_ID"],
                                                    "PLTelemetryDeckAppID": FAKE_IDS["TELEMETRYDECK_APP_ID"]})
        self.assertEqual([c[1] for c in calls], ["archive", "-exportArchive"])
        for value in FAKE_IDS.values():
            self.assertNotIn(value, out.getvalue() + err.getvalue(), "an id is never printed")

    def test_upload_builds_nothing_when_infisical_cannot_give_an_id(self):
        self.ready_repo()
        for key, answer, said in (("GOOGLE_IOS_CLIENT_ID", None, "Google client id could not be written"),
                                  ("SPOTIFY_CLIENT_ID", None, "Spotify client id could not be written"),
                                  ("SPOTIFY_CLIENT_ID", "", "SPOTIFY_CLIENT_ID is empty in Infisical"),
                                  ("TELEMETRYDECK_APP_ID", None, "TelemetryDeck app id could not be written"),
                                  ("TELEMETRYDECK_APP_ID", "", "TELEMETRYDECK_APP_ID is empty in Infisical")):
            for name, value in FAKE_IDS.items():
                with open(os.path.join(self.infisical, name), "w") as f:
                    f.write(value + "\n")
            if answer is None:
                os.remove(os.path.join(self.infisical, key))  # Infisical signed out or without the key
            else:
                with open(os.path.join(self.infisical, key), "w") as f:
                    f.write(answer)
            asked = []
            calls, runner = self.fake_xcodebuild()
            with self.assertRaises(release.ReleaseError, msg=key) as raised:
                self.upload(False, lambda v, b, c: asked.append(v) or True, runner)
            self.assertIn(said, str(raised.exception))
            self.assertIn("nothing was built or uploaded", str(raised.exception))
            self.assertEqual((asked, calls, self.repo.git("tag")), ([], [], ""), "refused before the yes and the archive")

    # Issue #838: when its session has expired, `infisical secrets get` signs in again first, and the sign-in prints this welcome on
    # the same output ahead of the value (login.go, Infisical CLI 0.45.15; the account is a stand-in). The writers kept it, so
    # Google.local.xcconfig held four lines and the account's name, and the real archive stopped with "expected a '='".
    def test_upload_builds_nothing_when_infisical_prints_more_than_the_id(self):
        self.ready_repo()
        welcome = ">>>> Welcome to Infisical! You are now logged in as someone@example.com <<<< \n\nQuick links\n"
        for key, answer, said in (
                ("GOOGLE_IOS_CLIENT_ID", welcome + FAKE_IDS["GOOGLE_IOS_CLIENT_ID"],
                 "Infisical printed more than the GOOGLE_IOS_CLIENT_ID value, such as its welcome after signing in again, "
                 "so Config/Google.local.xcconfig was not written"),
                ("SPOTIFY_CLIENT_ID", welcome + FAKE_IDS["SPOTIFY_CLIENT_ID"],
                 "Infisical printed more than the SPOTIFY_CLIENT_ID value"),
                ("TELEMETRYDECK_APP_ID", welcome + FAKE_IDS["TELEMETRYDECK_APP_ID"],
                 "Infisical printed more than the TELEMETRYDECK_APP_ID value"),
                ("SPOTIFY_CLIENT_ID", FAKE_IDS["GOOGLE_IOS_CLIENT_ID"],
                 "SPOTIFY_CLIENT_ID in Infisical is not a Spotify client id of 32 hexadecimal characters, "
                 "so Config/Spotify.local.xcconfig was not written"),
                ("TELEMETRYDECK_APP_ID", FAKE_IDS["SPOTIFY_CLIENT_ID"],
                 "TELEMETRYDECK_APP_ID in Infisical is not a TelemetryDeck app id, which is a UUID")):
            for name, value in FAKE_IDS.items():
                with open(os.path.join(self.infisical, name), "w") as f:
                    f.write((answer if name == key else value) + "\n")
            asked = []
            calls, runner = self.fake_xcodebuild()
            with self.assertRaises(release.ReleaseError, msg=key) as raised:
                self.upload(False, lambda v, b, c: asked.append(v) or True, runner)
            self.assertIn(said, str(raised.exception))
            for leak in ("someone@example.com", ">>>>", "Quick links", *FAKE_IDS.values()):
                self.assertNotIn(leak, str(raised.exception))
            self.assertEqual((asked, calls, self.repo.git("tag")), ([], [], ""), "refused before the yes and the archive")

    def test_upload_refuses_an_archive_whose_ids_are_all_empty_like_0_2_1_and_0_2_2(self):
        origin = self.ready_repo()
        calls, runner = self.fake_xcodebuild(left_out=("PLGoogleClientID", "PLSpotifyClientID", "PLTelemetryDeckAppID"))
        with self.assertRaises(release.ReleaseError) as raised:
            self.upload(False, lambda v, b, c: True, runner)
        self.assertIn("PLGoogleClientID, PLSpotifyClientID and PLTelemetryDeckAppID are empty", str(raised.exception))
        self.assertIn("Sign in with Google, the in-app Spotify player or the anonymous usage signals", str(raised.exception))
        self.assertEqual([c[1] for c in calls], ["archive"], "nothing was uploaded")
        self.assertFalse(os.path.exists(calls[0][calls[0].index("-archivePath") + 1]), "the Organizer cannot offer the archive")
        self.assertEqual(self.repo.git("tag"), "")
        self.assertEqual(subprocess.run(["git", "--git-dir", origin, "tag"], capture_output=True, text=True).stdout, "")

    def test_upload_refuses_an_archive_with_one_empty_client_id(self):
        self.ready_repo()
        calls, runner = self.fake_xcodebuild(left_out=("PLSpotifyClientID",))
        with self.assertRaises(release.ReleaseError) as raised:
            self.upload(False, lambda v, b, c: True, runner)
        self.assertIn("PLSpotifyClientID is empty", str(raised.exception))
        self.assertNotIn("PLGoogleClientID", str(raised.exception))
        self.assertEqual([c[1] for c in calls], ["archive"])
        self.assertEqual(self.repo.git("tag"), "")

    def test_upload_refuses_an_archive_without_the_telemetrydeck_app_id(self):
        origin = self.ready_repo()
        calls, runner = self.fake_xcodebuild(left_out=("PLTelemetryDeckAppID",))
        with self.assertRaises(release.ReleaseError) as raised:
            self.upload(False, lambda v, b, c: True, runner)
        self.assertIn("PLTelemetryDeckAppID is empty, so it would ship without the anonymous usage signals", str(raised.exception))
        self.assertEqual([c[1] for c in calls], ["archive"], "nothing was uploaded")
        self.assertFalse(os.path.exists(calls[0][calls[0].index("-archivePath") + 1]), "the Organizer cannot offer the archive")
        self.assertEqual(self.repo.git("tag"), "")
        self.assertEqual(subprocess.run(["git", "--git-dir", origin, "tag"], capture_output=True, text=True).stdout, "")

    def test_upload_without_the_captains_yes_builds_nothing(self):
        self.ready_repo()
        calls, runner = self.fake_xcodebuild()
        with self.assertRaises(release.ReleaseError):
            self.upload(False, lambda v, b, c: False, runner)
        self.assertEqual(calls, [])
        self.assertEqual(self.repo.git("tag"), "")

    def test_a_failed_archive_or_upload_leaves_no_tag(self):
        origin = self.ready_repo()
        for kwargs in ({"archive_code": 65}, {"export_code": 70}, {"export_out": "** EXPORT SUCCEEDED **\n"}):
            calls, runner = self.fake_xcodebuild(**kwargs)
            with self.assertRaises(release.ReleaseError, msg=kwargs):
                self.upload(False, lambda v, b, c: True, runner)
            self.assertEqual(self.repo.git("tag"), "", kwargs)
        self.assertEqual(subprocess.run(["git", "--git-dir", origin, "tag"], capture_output=True, text=True).stdout, "")

    def test_a_failed_push_keeps_the_tag_and_says_how_to_push_it(self):
        self.ready_repo()
        self.repo.git("remote", "set-url", "origin", "/nonexistent/origin.git")
        calls, runner = self.fake_xcodebuild()
        with self.assertRaises(release.ReleaseError) as raised:
            self.upload(False, lambda v, b, c: True, runner)
        self.assertIn("git push origin refs/tags/v0.2.0-b1.1", str(raised.exception))
        self.assertEqual(self.repo.git("tag").strip(), "v0.2.0-b1.1")

    def script_env(self):
        """The environment for release.py run as its own process: this test's nightly folder, and no other Mac to ssh to."""
        return {**os.environ, "PL_NIGHTLY_REMOTES": "", "PL_NIGHTLY_HOME": self.nightly}

    def test_upload_with_no_answer_or_no_xcodebuild_refuses_in_one_line(self):
        self.ready_repo()
        script = os.path.join(os.path.dirname(os.path.abspath(release.__file__)), "release.py")
        done = subprocess.run([sys.executable, script, "upload", "--commit", self.passed], cwd=self.root, stdin=subprocess.DEVNULL,
                              capture_output=True, text=True, env=self.script_env())
        self.assertEqual(done.returncode, 1)
        self.assertNotIn("Traceback", done.stderr)
        self.assertIn("nothing was built", done.stderr)
        self.assertEqual(self.repo.git("tag"), "")
        with self.assertRaises(release.ReleaseError):
            release.run(["/nonexistent/xcodebuild", "archive"], self.root)

    def test_upload_has_no_way_to_skip_the_typed_yes(self):
        self.ready_repo()
        script = os.path.join(os.path.dirname(os.path.abspath(release.__file__)), "release.py")
        for answer in ("no\n", ""):
            done = subprocess.run([sys.executable, script, "upload", "--commit", self.passed, "--yes"], cwd=self.root, input=answer,
                                  capture_output=True, text=True, env=self.script_env())
            self.assertNotEqual(done.returncode, 0, answer)
            self.assertEqual(self.repo.git("tag"), "", answer)
        done = subprocess.run([sys.executable, script, "upload", "--commit", self.passed], cwd=self.root, input="no\n",
                              capture_output=True, text=True, env=self.script_env())
        self.assertEqual(done.returncode, 1)
        self.assertNotIn("Traceback", done.stderr)
        self.assertEqual(self.repo.git("tag"), "")


@unittest.skipUnless(os.environ.get("PL_REAL_CLONE_ARCHIVE") == "1",
                     "archives the real project for several minutes; run it with PL_REAL_CLONE_ARCHIVE=1 when upload's clone path changes")
class RealCloneArchiveTests(unittest.TestCase):
    """PLS-813 part 2, the plan's done-when: a passed commit that has newer merges on main is archived from a clean clone of this
    repository with the real xcodebuild (unsigned: CODE_SIGNING_ALLOWED=NO and no -allowProvisioningUpdates), with stand-in Infisical,
    export and Apple. Tags go to a throwaway bare origin, never to this repository's."""

    def test_the_archive_of_the_clone_carries_the_stamp_and_the_three_ids_and_nothing_is_left(self):
        here = release.root_of(TOOLS)
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        bare, root = os.path.join(tmp.name, "origin.git"), os.path.join(tmp.name, "work")
        git = lambda *a, cwd=root: subprocess.run(["git", *a], cwd=cwd, capture_output=True, text=True, check=True).stdout
        subprocess.run(["git", "clone", "-q", "--bare", "--local", here, bare], check=True)
        # The clone's main is this repository's newest origin/main, whatever local branch main holds.
        git("update-ref", "refs/heads/main", git("rev-parse", "origin/main", cwd=here).strip(), cwd=bare)
        subprocess.run(["git", "clone", "-q", "--local", bare, root], check=True)
        passed = git("rev-parse", "origin/main~1").strip()  # the passed commit; origin/main has a newer merge
        version, build_floor = release.read_version_at(root, passed)
        tagged = release.build_tags(root)  # read before the upload makes its own tag
        expected = max([k for k in (release.build_key(build_floor), max(tagged) if tagged else None) if k])[0] + 1
        nightly = os.path.join(tmp.name, "nightly")
        os.makedirs(os.path.join(nightly, "runs", "1"))
        release.write(os.path.join(nightly, "runs", "1", "result"), f"passed {passed}\n")
        infisical = os.path.join(tmp.name, "bin")
        os.makedirs(infisical)
        known = {"GOOGLE_IOS_CLIENT_ID": FAKE_IDS["GOOGLE_IOS_CLIENT_ID"], "SPOTIFY_CLIENT_ID": FAKE_IDS["SPOTIFY_CLIENT_ID"],
                 "TELEMETRYDECK_APP_ID": FAKE_IDS["TELEMETRYDECK_APP_ID"]}
        for key, value in known.items():
            release.write(os.path.join(tmp.name, key), value + "\n")
        release.write(os.path.join(infisical, "infisical"), f'#!/bin/sh\nfor a in "$@"; do [ -f "{tmp.name}/$a" ] && exec cat "{tmp.name}/$a"; done\nexit 1\n')
        os.chmod(os.path.join(infisical, "infisical"), 0o755)
        old = os.environ["PATH"]
        os.environ["PATH"] = infisical + os.pathsep + old
        self.addCleanup(os.environ.__setitem__, "PATH", old)
        seen = {}

        def runner(cmd, cwd):
            if "archive" in cmd:
                seen["derived"] = cmd[cmd.index("-derivedDataPath") + 1]
                seen["clone"] = cwd
                cmd = [c for c in cmd if c != "-allowProvisioningUpdates"] + ["CODE_SIGNING_ALLOWED=NO"]
                code, out = release.run(cmd, cwd, tee=False)
                seen["archive"] = cmd[cmd.index("-archivePath") + 1]
                if code == 0:
                    with open(os.path.join(seen["archive"], release.ARCHIVED_INFO), "rb") as f:
                        seen["info"] = plistlib.load(f)
                return code, out
            return 0, "Upload succeeded\n"  # stand-in export: no Apple
        folders = lambda: set(glob.glob(os.path.join(tempfile.gettempdir(), "praiselineup-upload-*")))
        before = folders()
        tags = release.cmd_upload(root, passed, None, False, lambda v, b, c: True, runner, archives=os.path.join(tmp.name, "Archives"),
                                  nightly_home=nightly, nightly_remotes=[])
        info = seen["info"]
        self.assertEqual(tags, [f"v{version}-b{expected}.1"])
        self.assertEqual(info["CFBundleShortVersionString"], version)
        self.assertEqual(info["CFBundleVersion"], f"{expected}.1")
        for _, setting, key in CONFIGS:
            self.assertEqual(info[key], known[{"PL_GOOGLE_CLIENT_ID": "GOOGLE_IOS_CLIENT_ID", "PL_SPOTIFY_CLIENT_ID": "SPOTIFY_CLIENT_ID",
                                               "PL_TELEMETRYDECK_APP_ID": "TELEMETRYDECK_APP_ID"}[setting]])
        self.assertFalse(os.path.exists(seen["clone"]) or os.path.exists(seen["derived"]), "the clone and its derived data are gone")
        self.assertEqual(git("rev-parse", f"{tags[0]}^{{commit}}").strip(), passed)
        self.assertEqual(git("tag", "--list", tags[0], cwd=bare).split(), tags)
        self.assertEqual(folders() - before, set(), "no work folder is left")


if __name__ == "__main__":
    unittest.main()
