#!/usr/bin/env python3
"""Tests for ios/Tools/release.py (PLS-311 plan A, task 2).

Intent (PLS-311, the captain's words: "how about the plan for Production application release, versioning, change log
and infrastructure for production?"): the app carries a real version and a build number that only rises, a change log
drafted from commit subjects, What's New text in English and Dutch, and release tags. The fixtures are throwaway git
repositories with the Xcode project's real version lines and this project's real commit subjects.
Run with: python3 ios/Tools/test_release.py
"""

import contextlib
import io
import os
import plistlib
import shutil
import subprocess
import sys
import tempfile
import unittest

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
        os.makedirs(os.path.join(self.root, "ios", "Config"), exist_ok=True)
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

    def test_bump_numbers_builds_upload_dot_attempt_from_the_reset_and_never_goes_back(self):
        # The captain's words (PLS-433): "i want a build like in infinitary it test flight it says 0.15.0(21.1)".
        for s in SUBJECTS:
            self.repo.commit(s)  # the commit count plays no part any more
        with self.assertRaises(release.ReleaseError):
            release.cmd_bump(self.root, "0.1.0", None)  # still a whole-number build under 0.1.0
        self.assertEqual(release.cmd_bump(self.root, "0.2.0", None), ("0.2.0", "1.1"))
        self.assertEqual(release.read_version(self.root), ("0.2.0", "1.1"))
        self.assertEqual(release.cmd_bump(self.root, "0.2.0", None), ("0.2.0", "2.1"))
        self.assertEqual(release.cmd_bump(self.root, "0.3.0", None), ("0.3.0", "3.1"))
        for version, build in (("0.2.0", None), ("0.3.1", "3.1"), ("0.3.1", "2.1"), ("0.3.1", "5"), ("0.3.1", "5.2"),
                               ("0.3.1", "10000.1"), ("0.3.1", "0.1"), ("1.0", None)):
            with self.assertRaises(release.ReleaseError, msg=(version, build)):
                release.cmd_bump(self.root, version, build)
        self.assertEqual(release.cmd_bump(self.root, "0.3.1", "10.1"), ("0.3.1", "10.1"))
        self.assertEqual(release.cmd_bump(self.root, "0.3.1", None), ("0.3.1", "11.1"))  # 11 above 10, not text order

    def test_status_and_tags_name_the_dotted_build(self):
        release.write_version(self.root, "0.2.0", "1.1")
        self.assertEqual(release.read_version(self.root), ("0.2.0", "1.1"))
        self.repo.write("docs/release-notes/0.2.0/en.txt", "New.\n")
        self.repo.write("docs/release-notes/0.2.0/nl.txt", "Nieuw.\n")
        release.cmd_changelog(self.root, "0.2.0", "2026-12-01")
        self.repo.commit("chore(release): 0.2.0 (1.1)")
        self.assertEqual(release.cmd_tag(self.root, False), ["v0.2.0-b1.1"])
        self.assertEqual(release.RELEASE_TAG.match("v0.2.0-b1.1"), None)  # a build tag is never a release tag

    def test_changelog_keeps_user_visible_commits_and_drops_chores(self):
        for s in SUBJECTS:
            self.repo.commit(s)
        section = release.cmd_changelog(self.root, "1.0.0", "2026-12-01")
        self.assertIn("## [1.0.0] - 2026-12-01", section)
        self.assertIn("### Added\n\n- use the updated Praise Lineup logo in the app and design system\n- start over, sign out and delete with keep-or-erase choices\n", section)
        self.assertIn("### Fixed\n\n- fix the tuner", section)
        self.assertIn("### Changed (breaking)\n\n- drop the old sign-in", section)
        for dropped in ("tech spec", "test server", "wrapper", "Google and Spotify"):
            self.assertNotIn(dropped, section)
        text = release.read(os.path.join(self.root, release.CHANGELOG))
        self.assertTrue(text.index("[Unreleased]") < text.index("[1.0.0]"))
        with self.assertRaises(release.ReleaseError):
            release.cmd_changelog(self.root, "1.0.0", "2026-12-01")

    def test_changelog_starts_after_the_last_release_tag_not_a_build_tag(self):
        self.repo.commit("feat: old thing")
        self.repo.git("tag", "-a", "v1.0.0", "-m", "x")
        self.repo.commit("feat: shipped later")
        self.repo.git("tag", "-a", "v1.0.0-b9", "-m", "x")
        self.repo.commit("fix: newest fix")
        self.assertEqual(release.last_release_tag(self.root), "v1.0.0")
        section = release.cmd_changelog(self.root, "1.0.1", "2026-12-02")
        self.assertIn("shipped later", section)
        self.assertIn("newest fix", section)
        self.assertNotIn("old thing", section)

    def test_whats_new_needs_english_and_dutch_within_the_store_limit(self):
        self.assertEqual(len(release.check_notes(self.root, "1.0.0")), 2)
        self.repo.write("docs/release-notes/1.0.0/en.txt", "New: lineups.\n")
        self.repo.write("docs/release-notes/1.0.0/nl.txt", "x" * 4001)
        problems = release.check_notes(self.root, "1.0.0")
        self.assertEqual(len(problems), 1)
        self.assertIn("nl.txt is 4001 characters", problems[0])
        self.repo.write("docs/release-notes/1.0.0/nl.txt", "Nieuw: lineups.\n")
        self.assertEqual(release.check_notes(self.root, "1.0.0"), [])

    def test_tag_refuses_until_notes_changelog_and_a_clean_tree_are_ready(self):
        release.cmd_bump(self.root, "1.0.0", "9.1")
        with self.assertRaises(release.ReleaseError) as raised:
            release.cmd_tag(self.root, True)
        self.assertIn("en.txt is missing", str(raised.exception))
        self.assertIn("no section for 1.0.0", str(raised.exception))
        self.assertIn("uncommitted", str(raised.exception))
        self.repo.write("docs/release-notes/1.0.0/en.txt", "New: lineups.\n")
        self.repo.write("docs/release-notes/1.0.0/nl.txt", "Nieuw: lineups.\n")
        release.cmd_changelog(self.root, "1.0.0", "2026-12-01")
        self.repo.commit("chore(release): 1.0.0 (9.1)")
        self.assertEqual(release.cmd_tag(self.root, True), ["v1.0.0-b9.1", "v1.0.0"])
        self.assertIn("v1.0.0-b9.1", self.repo.git("tag"))
        with self.assertRaises(release.ReleaseError):
            release.cmd_tag(self.root, False)  # same build again

    def test_bump_counts_build_tags_from_any_branch_and_refuses_a_held_number(self):
        # PLS-565 option B, piece 1: the next upload number comes from the highest build tag, not from this copy only.
        release.cmd_bump(self.root, "0.2.0", None)  # 1.1 in the project
        self.repo.git("tag", "-a", "v0.2.0-b4.1", "-m", "x")  # an upload this copy's project file has not seen
        self.repo.git("tag", "-a", "v0.1.0-b352", "-m", "x")  # a whole-number build tag is no upload number
        self.assertEqual(release.cmd_bump(self.root, "0.2.0", None), ("0.2.0", "5.1"))
        for wanted in ("4.1", "2.1"):
            with self.assertRaises(release.ReleaseError, msg=wanted):
                release.cmd_bump(self.root, "0.2.0", wanted)
        self.assertEqual(release.cmd_bump(self.root, "0.2.0", "9.1"), ("0.2.0", "9.1"))

    def test_bump_tag_and_upload_run_on_main_and_release_branches_only(self):
        # PLS-565 option B, piece 2: a fix to a released build is built on release/X.Y, cut from its vX.Y.* tag; no other branch builds.
        origin = self.ready_repo()
        self.repo.git("tag", "-a", "v0.2.0-b1.1", "-m", "x")
        calls, runner = self.fake_xcodebuild()
        for branch in ("inf/fix-something", "develop", "release/0.2.1", "release/v0.2"):
            self.repo.git("checkout", "-q", "-b", branch)
            with self.assertRaises(release.ReleaseError, msg=branch):
                release.cmd_bump(self.root, "0.2.1", None)
            with self.assertRaises(release.ReleaseError, msg=branch):
                release.cmd_tag(self.root, False)
            with self.assertRaises(release.ReleaseError, msg=branch):
                self.upload(False, lambda v, b: True, runner)
            self.repo.git("checkout", "-q", "main")
        self.assertEqual(calls, [])
        self.repo.git("checkout", "-q", "--detach")
        with self.assertRaises(release.ReleaseError):
            release.cmd_bump(self.root, "0.2.1", None)
        self.repo.git("checkout", "-q", "-b", "release/0.2", "v0.2.0-b1.1")
        with self.assertRaises(release.ReleaseError):  # release/0.2 holds 0.2.Z only
            release.cmd_bump(self.root, "0.3.0", None)
        self.assertEqual(release.cmd_bump(self.root, "0.2.1", None), ("0.2.1", "2.1"))
        self.repo.write("docs/release-notes/0.2.1/en.txt", "Fix.\n")
        self.repo.write("docs/release-notes/0.2.1/nl.txt", "Fix.\n")
        release.cmd_changelog(self.root, "0.2.1", "2026-12-02")
        self.repo.commit("chore(release): 0.2.1 (2.1)")
        self.assertEqual(self.upload(True, lambda v, b: True, runner), ["v0.2.1-b2.1", "v0.2.1"])
        self.repo.git("checkout", "-q", "main")
        self.assertEqual(release.cmd_bump(self.root, "0.3.0", None), ("0.3.0", "3.1"))  # main counts the tag from the branch

    def ready_repo(self, passed=True):
        release.write_version(self.root, "0.2.0", "1.1")
        self.repo.write("docs/release-notes/0.2.0/en.txt", "New.\n")
        self.repo.write("docs/release-notes/0.2.0/nl.txt", "Nieuw.\n")
        release.cmd_changelog(self.root, "0.2.0", "2026-12-01")
        self.repo.commit("chore(release): 0.2.0 (1.1)")
        if passed:
            self.pass_nightly()
        origin = tempfile.TemporaryDirectory()
        self.addCleanup(origin.cleanup)
        subprocess.run(["git", "init", "-q", "--bare", origin.name], check=True)
        self.repo.git("remote", "add", "origin", origin.name)
        return origin.name

    def fake_xcodebuild(self, archive_code=0, export_code=0, export_out="** EXPORT SUCCEEDED **\nUpload succeeded\n", left_out=()):
        """A stand-in xcodebuild. Its archive holds the app's Info.plist filled as Xcode fills it: each client id key takes the value of
        its ios/Config/*.local.xcconfig, and is empty when the file is missing or the key is in `left_out`, a build that does not read it."""
        calls = []
        archives = tempfile.TemporaryDirectory()
        self.addCleanup(archives.cleanup)
        self.archives = archives.name

        def runner(cmd, cwd):
            calls.append(cmd)
            if "archive" in cmd:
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
        return release.cmd_upload(self.root, release_too, confirm, runner, archives=self.archives, **kw)

    def pass_nightly(self, commit=None, status="passed"):
        commit = commit or self.repo.git("rev-parse", "HEAD").strip()
        run = os.path.join(self.nightly, "runs", f"2026-12-01-02300{len(os.listdir(os.path.join(self.nightly, 'runs')))}")
        os.makedirs(run)
        with open(os.path.join(run, "result"), "w") as f:
            f.write(f"{status} {commit}\n")
        return commit

    def test_upload_builds_only_a_commit_the_nightly_run_passed(self):
        # PLS-565 option B, piece 4: upload refuses a commit without a passing nightly full run; release-only commits may follow it.
        self.ready_repo(passed=False)
        calls, runner = self.fake_xcodebuild()
        for status in ("failed",):  # a failed run covers nothing
            self.pass_nightly(status=status)
        for overrides in ({}, {"override": "hotfix"}):  # no run, no override typed: nothing is built
            with self.assertRaises(release.ReleaseError, msg=overrides) as raised:
                self.upload(False, lambda v, b: True, runner, **overrides)
            self.assertIn("nightly" if not overrides else "override", str(raised.exception))
        self.assertEqual((calls, self.repo.git("tag")), ([], ""))
        covered = self.pass_nightly()
        self.repo.write("docs/release-notes/0.2.0/en.txt", "New, edited.\n")
        self.repo.commit("chore(release): edit notes")  # release files only on top of the passed commit
        self.upload(False, lambda v, b: True, runner)
        self.assertIn(covered[:8], self.repo.git("tag", "-n1", "v0.2.0-b1.1"))
        self.assertNotIn("override", self.repo.git("tag", "-n1", "v0.2.0-b1.1"))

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

    def test_the_command_the_other_mac_runs_reads_its_result_files_in_sh_and_zsh(self):
        self.ready_repo(passed=False)
        head = self.repo.git("rev-parse", "HEAD").strip()
        for shell in ("sh", "/bin/zsh"):
            self.fake_ssh("", home=self.other_mac_home(f"failed {'1' * 40}", f"passed {head}"), shell=shell)
            self.assertEqual(release.remote_passed_commits("ci@build-mac"), [head], shell)
            self.assertEqual(release.nightly_cover(self.root, self.nightly, ["ci@build-mac"]), head, shell)
            self.fake_ssh("", home=self.other_mac_home(), shell=shell)  # no run yet: covers nothing, does not crash
            self.assertEqual(release.remote_passed_commits("ci@build-mac"), [], shell)

    def test_an_unreachable_mac_says_why_and_the_refusal_names_it(self):
        self.ready_repo(passed=False)
        self.fake_ssh("", 255)
        calls, runner = self.fake_xcodebuild()
        err = io.StringIO()
        with contextlib.redirect_stderr(err), self.assertRaises(release.ReleaseError) as raised:
            self.upload(False, lambda v, b: True, runner, nightly_remotes=["ci@build-mac"])
        self.assertIn("ssh exit 255", err.getvalue())
        self.assertIn("no route", err.getvalue())
        self.assertIn("ci@build-mac", str(raised.exception))

    def test_a_passed_nightly_run_on_another_mac_covers_the_upload(self):
        # The nightly may run on another Mac; upload must accept that Mac's `result`.
        self.ready_repo(passed=False)
        head = self.repo.git("rev-parse", "HEAD").strip()
        calls, runner = self.fake_xcodebuild()
        ssh_log = self.fake_ssh(f"failed {head}\npassed {head}\n")
        self.upload(False, lambda v, b: True, runner, nightly_remotes=["ci@build-mac"])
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
            self.assertIsNone(release.nightly_cover(self.root, self.nightly, ["ci@build-mac"]), output)
        calls, runner = self.fake_xcodebuild()
        with self.assertRaises(release.ReleaseError):
            self.upload(False, lambda v, b: True, runner, nightly_remotes=["ci@build-mac"])
        self.assertEqual((calls, self.repo.git("tag")), ([], ""))

    def test_a_remote_that_is_not_a_plain_ssh_destination_is_never_run(self):
        self.ready_repo(passed=False)
        head = self.repo.git("rev-parse", "HEAD").strip()
        ssh_log = self.fake_ssh(f"passed {head}\n")
        for bad in ("-oProxyCommand=touch /tmp/x", "a b", "", "x;y"):
            self.assertIsNone(release.nightly_cover(self.root, self.nightly, [bad]), bad)
        self.assertEqual(ssh_log(), "")

    def test_no_remotes_configured_runs_no_ssh(self):
        self.ready_repo(passed=False)
        head = self.repo.git("rev-parse", "HEAD").strip()
        ssh_log = self.fake_ssh(f"passed {head}\n")
        self.assertIsNone(release.nightly_cover(self.root, self.nightly))
        self.assertIsNone(release.nightly_cover(self.root, self.nightly, []))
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

    def test_a_product_change_after_the_passed_run_is_not_covered(self):
        self.ready_repo(passed=False)
        self.pass_nightly()
        self.repo.write("ios/PraiseLineup/App.swift", "// new\n")
        self.repo.commit("feat: something")
        self.assertIsNone(release.nightly_cover(self.root, self.nightly))
        self.repo.git("checkout", "-q", "-b", "other", "HEAD~2")  # a passed commit not in this history covers nothing
        self.repo.commit("feat: elsewhere")
        self.assertIsNone(release.nightly_cover(self.root, self.nightly))

    def test_a_project_change_beyond_the_version_after_the_passed_run_is_not_covered(self):
        self.ready_repo(passed=False)
        covered = self.pass_nightly()
        release.write_version(self.root, "0.2.0", "1.2")
        self.repo.commit("chore(release): 0.2.0 (1.2)")  # the version alone changed: still covered
        self.assertEqual(release.nightly_cover(self.root, self.nightly), covered)
        with open(os.path.join(self.root, release.PBXPROJ), "a") as f:
            f.write("\t\t\t\tIPHONEOS_DEPLOYMENT_TARGET = 26.0;\n")
        self.repo.commit("chore(release): 0.2.0 (1.2)")  # a build setting rides along with the release commit
        self.assertIsNone(release.nightly_cover(self.root, self.nightly))

    def test_the_guides_version_row_rides_with_the_release_commit_but_no_other_line_does(self):
        # PLS-850: 73cc2da changed only release files plus the guide's Version row, and the upload refused it.
        guide = release.TESTFLIGHT_GUIDE
        self.repo.write(guide, "| Lowest iOS | 27.0 |\n| Version | 0.2.0, build 1.1 |\n| Server | test |\n")
        self.repo.commit("docs: guide")
        self.ready_repo(passed=False)
        covered = self.pass_nightly()
        self.repo.write(guide, "| Lowest iOS | 27.0 |\n| Version | 0.2.0, build 1.2 |\n| Server | test |\n")
        self.repo.commit("chore(release): 0.2.0 (1.2)")
        self.assertEqual(release.nightly_cover(self.root, self.nightly), covered)
        self.repo.write(guide, "| Lowest iOS | 28.0 |\n| Version | 0.2.0, build 1.2 |\n| Server | test |\n")
        self.repo.commit("chore(release): 0.2.0 (1.2)")
        self.assertIsNone(release.nightly_cover(self.root, self.nightly))

    def test_an_override_needs_the_typed_yes_and_goes_into_the_tag_message(self):
        self.ready_repo(passed=False)
        calls, runner = self.fake_xcodebuild()
        with self.assertRaises(release.ReleaseError):  # the captain declines the override
            self.upload(False, lambda v, b: True, runner, override="fix for the church", confirm_override=lambda c, r: False)
        self.assertEqual((calls, self.repo.git("tag")), ([], ""))
        self.upload(False, lambda v, b: True, runner, override="fix for the church", confirm_override=lambda c, r: True)
        message = self.repo.git("tag", "-n1", "v0.2.0-b1.1")
        self.assertIn("override by the captain", message)
        self.assertIn("fix for the church", message)

    def test_upload_tags_and_pushes_only_after_upload_succeeded(self):
        origin = self.ready_repo()
        calls, runner = self.fake_xcodebuild()
        tags = self.upload(True, lambda v, b: True, runner)
        self.assertEqual(tags, ["v0.2.0-b1.1", "v0.2.0"])
        self.assertEqual([c[1] for c in calls], ["archive", "-exportArchive"])
        self.assertIn(release.EXPORT_OPTIONS, calls[1])
        archive = calls[0][calls[0].index("-archivePath") + 1]
        self.assertEqual(os.path.dirname(os.path.dirname(archive)), self.archives)
        self.assertEqual(os.path.basename(archive), "PraiseLineup 0.2.0 (1.1).xcarchive")
        self.assertTrue(os.path.isdir(archive), "the archive with its dSYMs is kept for the Organizer")
        self.assertFalse(os.path.exists(calls[1][calls[1].index("-exportPath") + 1]), "the export folder is removed")
        for call in calls:  # automatic signing fetches the distribution profile only with this flag
            self.assertIn("-allowProvisioningUpdates", call)
        pushed = subprocess.run(["git", "--git-dir", origin, "tag"], capture_output=True, text=True).stdout.split()
        self.assertEqual(sorted(pushed), ["v0.2.0", "v0.2.0-b1.1"])
        with self.assertRaises(release.ReleaseError):  # the same build again is refused before anything is built
            self.upload(False, lambda v, b: True, runner)
        self.assertEqual(len(calls), 2)

    # Issue #814: the 0.2.1 and 0.2.2 TestFlight builds carried empty Google and Spotify client ids, so testers had no Sign in with
    # Google and no in-app Spotify player. Issue #834: they carried an empty TelemetryDeck app id too, so they sent none of the
    # anonymous usage signals. Every build `upload` sends must carry all three ids from Infisical, and an archive with an empty id must
    # never be uploaded.
    def test_upload_writes_every_id_from_infisical_into_the_build(self):
        self.ready_repo()
        calls, runner = self.fake_xcodebuild()
        out, err = io.StringIO(), io.StringIO()
        with contextlib.redirect_stdout(out), contextlib.redirect_stderr(err):
            tags = self.upload(False, lambda v, b: True, runner)
        self.assertEqual(tags, ["v0.2.0-b1.1"])
        self.assertEqual(self.archived_ids(calls), {"PLGoogleClientID": FAKE_IDS["GOOGLE_IOS_CLIENT_ID"],
                                                    "PLSpotifyClientID": FAKE_IDS["SPOTIFY_CLIENT_ID"],
                                                    "PLTelemetryDeckAppID": FAKE_IDS["TELEMETRYDECK_APP_ID"]})
        self.assertEqual([c[1] for c in calls], ["archive", "-exportArchive"])
        for value in FAKE_IDS.values():
            self.assertNotIn(value, out.getvalue() + err.getvalue(), "an id is never printed")
        self.assertEqual(self.repo.git("status", "--porcelain"), "", "the written files are git-ignored")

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
                self.upload(False, lambda v, b: asked.append(v) or True, runner)
            self.assertIn(said, str(raised.exception))
            self.assertIn("nothing was built or uploaded", str(raised.exception))
            self.assertEqual((asked, calls, self.repo.git("tag")), ([], [], ""), "refused before the yes and the archive")

    # Issue #838: when its session has expired, `infisical secrets get` signs in again first, and the sign-in prints this welcome on
    # the same output ahead of the value (login.go, Infisical CLI 0.45.15; the account is a stand-in). The writers kept it, so
    # Google.local.xcconfig held four lines and the account's name, and the real archive stopped with "expected a '='".
    def test_upload_builds_nothing_when_infisical_prints_more_than_the_id(self):
        self.ready_repo()
        welcome = ">>>> Welcome to Infisical! You are now logged in as someone@example.com <<<< \n\nQuick links\n"
        files = {"GOOGLE_IOS_CLIENT_ID": "Google.local.xcconfig", "SPOTIFY_CLIENT_ID": "Spotify.local.xcconfig",
                 "TELEMETRYDECK_APP_ID": "TelemetryDeck.local.xcconfig"}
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
                with contextlib.suppress(FileNotFoundError):
                    os.remove(os.path.join(self.root, "ios", "Config", files[name]))
            asked = []
            calls, runner = self.fake_xcodebuild()
            with self.assertRaises(release.ReleaseError, msg=key) as raised:
                self.upload(False, lambda v, b: asked.append(v) or True, runner)
            self.assertIn(said, str(raised.exception))
            for leak in ("someone@example.com", ">>>>", "Quick links", *FAKE_IDS.values()):
                self.assertNotIn(leak, str(raised.exception))
            self.assertFalse(os.path.exists(os.path.join(self.root, "ios", "Config", files[key])), key)
            self.assertEqual((asked, calls, self.repo.git("tag")), ([], [], ""), "refused before the yes and the archive")

    def test_upload_refuses_an_archive_whose_ids_are_all_empty_like_0_2_1_and_0_2_2(self):
        origin = self.ready_repo()
        calls, runner = self.fake_xcodebuild(left_out=("PLGoogleClientID", "PLSpotifyClientID", "PLTelemetryDeckAppID"))
        with self.assertRaises(release.ReleaseError) as raised:
            self.upload(False, lambda v, b: True, runner)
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
            self.upload(False, lambda v, b: True, runner)
        self.assertIn("PLSpotifyClientID is empty", str(raised.exception))
        self.assertNotIn("PLGoogleClientID", str(raised.exception))
        self.assertEqual([c[1] for c in calls], ["archive"])
        self.assertEqual(self.repo.git("tag"), "")

    def test_upload_refuses_an_archive_without_the_telemetrydeck_app_id(self):
        origin = self.ready_repo()
        calls, runner = self.fake_xcodebuild(left_out=("PLTelemetryDeckAppID",))
        with self.assertRaises(release.ReleaseError) as raised:
            self.upload(False, lambda v, b: True, runner)
        self.assertIn("PLTelemetryDeckAppID is empty, so it would ship without the anonymous usage signals", str(raised.exception))
        self.assertEqual([c[1] for c in calls], ["archive"], "nothing was uploaded")
        self.assertFalse(os.path.exists(calls[0][calls[0].index("-archivePath") + 1]), "the Organizer cannot offer the archive")
        self.assertEqual(self.repo.git("tag"), "")
        self.assertEqual(subprocess.run(["git", "--git-dir", origin, "tag"], capture_output=True, text=True).stdout, "")

    def test_upload_without_the_captains_yes_builds_nothing(self):
        self.ready_repo()
        calls, runner = self.fake_xcodebuild()
        with self.assertRaises(release.ReleaseError):
            self.upload(False, lambda v, b: False, runner)
        self.assertEqual(calls, [])
        self.assertEqual(self.repo.git("tag"), "")

    def test_a_failed_archive_or_upload_leaves_no_tag(self):
        origin = self.ready_repo()
        for kwargs in ({"archive_code": 65}, {"export_code": 70}, {"export_out": "** EXPORT SUCCEEDED **\n"}):
            calls, runner = self.fake_xcodebuild(**kwargs)
            with self.assertRaises(release.ReleaseError, msg=kwargs):
                self.upload(False, lambda v, b: True, runner)
            self.assertEqual(self.repo.git("tag"), "", kwargs)
        self.assertEqual(subprocess.run(["git", "--git-dir", origin, "tag"], capture_output=True, text=True).stdout, "")

    def test_a_failed_push_keeps_the_tag_and_says_how_to_push_it(self):
        self.ready_repo()
        self.repo.git("remote", "set-url", "origin", "/nonexistent/origin.git")
        calls, runner = self.fake_xcodebuild()
        with self.assertRaises(release.ReleaseError) as raised:
            self.upload(False, lambda v, b: True, runner)
        self.assertIn("git push origin refs/tags/v0.2.0-b1.1", str(raised.exception))
        self.assertEqual(self.repo.git("tag").strip(), "v0.2.0-b1.1")

    def script_env(self):
        """The environment for release.py run as its own process: this test's nightly folder, and no other Mac to ssh to."""
        return {**os.environ, "PL_NIGHTLY_REMOTES": "", "PL_NIGHTLY_HOME": self.nightly}

    def test_upload_with_no_answer_or_no_xcodebuild_refuses_in_one_line(self):
        self.ready_repo()
        script = os.path.join(os.path.dirname(os.path.abspath(release.__file__)), "release.py")
        done = subprocess.run([sys.executable, script, "upload"], cwd=self.root, stdin=subprocess.DEVNULL,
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
            done = subprocess.run([sys.executable, script, "upload", "--yes"], cwd=self.root, input=answer,
                                  capture_output=True, text=True, env=self.script_env())
            self.assertNotEqual(done.returncode, 0, answer)
            self.assertEqual(self.repo.git("tag"), "", answer)
        done = subprocess.run([sys.executable, script, "upload"], cwd=self.root, input="no\n",
                              capture_output=True, text=True, env=self.script_env())
        self.assertEqual(done.returncode, 1)
        self.assertNotIn("Traceback", done.stderr)
        self.assertEqual(self.repo.git("tag"), "")


if __name__ == "__main__":
    unittest.main()
