#!/usr/bin/env python3
"""Tests for ios/Tools/check_archive.py (PLS-813, part 3).

Intent (PLS-813's approved plan, part 3: "build the release version in every run"): 0.2.1 and 0.2.2 reached TestFlight without the
Google, Spotify and TelemetryDeck ids, found only after upload (PLS-794, PLS-804). The full run now archives each tested commit unsigned and
this checker reads the archive for the ids, the live server address, the privacy manifest, the three extensions and the two switches
(Payments.releaseEnabled, LibraryHome.releaseEnabled) that must be false in a store build.

The fixtures are throwaway folders laid out like the archive Xcode wrote for PraiseLineup 0.2.3 (Products/Applications/PraiseLineup.app
with PlugIns/*.appex) and the app's own Release entitlements and switch lines; the ids are stand-ins shaped like the real ones.
Run with: python3 ios/Tools/test_check_archive.py
"""

import os
import plistlib
import shutil
import subprocess
import sys
import tempfile
import unittest

import check_archive

TOOLS = os.path.dirname(os.path.abspath(check_archive.__file__))
REPO = os.path.dirname(os.path.dirname(TOOLS))
IDS = {"PLGoogleClientID": "123456789012-abcdefghijklmnopqrstuvwxyz012345.apps.googleusercontent.com",
       "PLSpotifyClientID": "0123456789abcdef0123456789abcdef",
       "PLTelemetryDeckAppID": "0A1B2C3D-4E5F-4A6B-8C7D-9E0F1A2B3C4D"}
LIVE_ENTITLEMENTS = {"com.apple.developer.associated-domains": ["applinks:praiselineup.com"]}


def put_plist(path, value):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "wb") as f:
        plistlib.dump(value, f)


def put(path, data):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "wb") as f:
        f.write(data)


class Fixture(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.archive = os.path.join(tmp.name, "PraiseLineup 0.2.3 (4.1).xcarchive")
        self.source = os.path.join(tmp.name, "src")
        self.app = os.path.join(self.archive, check_archive.APP)
        put_plist(os.path.join(self.app, "Info.plist"), dict(IDS, CFBundleExecutable="PraiseLineup"))
        put(os.path.join(self.app, "PraiseLineup"), b"\xcf\xfa\xed\xfe https://praiselineup.com https://test.praiselineup.com")
        put_plist(os.path.join(self.app, "PrivacyInfo.xcprivacy"), {"NSPrivacyTracking": False, "NSPrivacyCollectedDataTypes": []})
        for name in check_archive.EXTENSIONS:
            appex = os.path.join(self.app, "PlugIns", f"{name}.appex")
            put_plist(os.path.join(appex, "Info.plist"), {"CFBundleExecutable": name})
            put(os.path.join(appex, name), b"\xcf\xfa\xed\xfe")
        put_plist(os.path.join(self.source, check_archive.RELEASE_ENTITLEMENTS), LIVE_ENTITLEMENTS)
        for path, _ in check_archive.SWITCHES:
            put(os.path.join(self.source, path), b"enum Switch {\n    static let releaseEnabled = false\n}\n")

    def problems(self):
        return check_archive.check(self.archive, self.source)


class GoodArchive(Fixture):
    def test_a_complete_archive_has_no_problem(self):
        self.assertEqual(self.problems(), [])

    def test_the_command_prints_nothing_and_exits_0(self):
        done = subprocess.run([sys.executable, "-I", os.path.join(TOOLS, "check_archive.py"), self.archive, self.source],
                              capture_output=True, text=True)
        self.assertEqual((done.returncode, done.stdout), (0, ""))

    def test_the_command_prints_each_problem_and_exits_1(self):
        shutil.rmtree(os.path.join(self.app, "PlugIns", "PraiseLineupShare.appex"))
        done = subprocess.run([sys.executable, "-I", os.path.join(TOOLS, "check_archive.py"), self.archive, self.source],
                              capture_output=True, text=True)
        self.assertEqual((done.returncode, done.stdout), (1, "the app does not embed the PraiseLineupShare extension\n"))


class Ids(Fixture):
    def test_an_empty_id_names_its_key_and_what_it_would_lose(self):
        put_plist(os.path.join(self.app, "Info.plist"), dict(IDS, PLGoogleClientID="", CFBundleExecutable="PraiseLineup"))
        self.assertEqual(self.problems(), ["the app's PLGoogleClientID is empty, so it would ship without Sign in with Google"])

    def test_an_id_left_out_of_the_plist_counts_as_empty(self):
        ids = {k: v for k, v in IDS.items() if k != "PLTelemetryDeckAppID"}
        put_plist(os.path.join(self.app, "Info.plist"), dict(ids, CFBundleExecutable="PraiseLineup"))
        self.assertEqual(self.problems(), ["the app's PLTelemetryDeckAppID is empty, so it would ship without the anonymous usage signals"])

    def test_an_id_that_is_only_spaces_counts_as_empty(self):
        put_plist(os.path.join(self.app, "Info.plist"), dict(IDS, PLSpotifyClientID="  ", CFBundleExecutable="PraiseLineup"))
        self.assertEqual(self.problems(), ["the app's PLSpotifyClientID is empty, so it would ship without the in-app Spotify player"])

    def test_an_archive_with_no_app_says_so_once(self):
        shutil.rmtree(self.app)
        self.assertIn("the archive holds no readable app Info.plist", self.problems()[0])


class LiveServer(Fixture):
    def test_a_binary_without_the_live_address_fails(self):
        put(os.path.join(self.app, "PraiseLineup"), b"https://test.praiselineup.com")
        self.assertEqual(self.problems(), ["the app's binary does not hold the live server address https://praiselineup.com"])

    def test_release_entitlements_naming_the_test_server_fail(self):
        put_plist(os.path.join(self.source, check_archive.RELEASE_ENTITLEMENTS),
                  {"com.apple.developer.associated-domains": ["applinks:test.praiselineup.com"]})
        self.assertEqual(len(self.problems()), 1)
        self.assertIn("must open invite links for praiselineup.com", self.problems()[0])

    def test_release_entitlements_naming_both_servers_fail(self):
        put_plist(os.path.join(self.source, check_archive.RELEASE_ENTITLEMENTS),
                  {"com.apple.developer.associated-domains": ["applinks:praiselineup.com", "applinks:test.praiselineup.com"]})
        self.assertEqual(len(self.problems()), 1)


class PrivacyManifest(Fixture):
    def test_a_missing_manifest_fails(self):
        os.remove(os.path.join(self.app, "PrivacyInfo.xcprivacy"))
        self.assertEqual(self.problems(), ["the app holds no PrivacyInfo.xcprivacy, which App Store Connect requires"])

    def test_a_manifest_without_its_declarations_fails(self):
        put_plist(os.path.join(self.app, "PrivacyInfo.xcprivacy"), {"NSPrivacyTracking": False})
        self.assertEqual(self.problems(), ["the app's PrivacyInfo.xcprivacy lacks NSPrivacyCollectedDataTypes"])

    def test_an_unreadable_manifest_fails(self):
        put(os.path.join(self.app, "PrivacyInfo.xcprivacy"), b"not a plist")
        self.assertIn("cannot be read", self.problems()[0])


class Extensions(Fixture):
    def test_each_missing_extension_is_named(self):
        for name in ("PraiseLineupWidget", "PraiseLineupNotifications"):
            shutil.rmtree(os.path.join(self.app, "PlugIns", f"{name}.appex"))
        self.assertEqual(self.problems(), ["the app does not embed the PraiseLineupWidget extension",
                                           "the app does not embed the PraiseLineupNotifications extension"])

    def test_an_extension_without_its_executable_fails(self):
        os.remove(os.path.join(self.app, "PlugIns", "PraiseLineupShare.appex", "PraiseLineupShare"))
        self.assertEqual(self.problems(), ["the PraiseLineupShare extension holds no executable"])


class Switches(Fixture):
    def test_payments_turned_on_fails(self):
        path = os.path.join(self.source, "ios/PraiseLineup/Purchase/Payments.swift")
        put(path, b"enum Payments {\n    static let releaseEnabled = true\n}\n")
        self.assertEqual(self.problems(), ["Payments.releaseEnabled is true; it must be false in a build for the store"])

    def test_the_library_home_turned_on_fails(self):
        path = os.path.join(self.source, "ios/PraiseLineup/Domain/LibraryHome.swift")
        put(path, b"enum LibraryHome {\n    static let releaseEnabled: Bool = true\n}\n")
        self.assertEqual(self.problems(), ["LibraryHome.releaseEnabled is true; it must be false in a build for the store"])

    def test_a_switch_the_checker_cannot_find_fails_instead_of_passing(self):
        path = os.path.join(self.source, "ios/PraiseLineup/Purchase/Payments.swift")
        put(path, b"enum Payments {\n    static var enabled: Bool { false }\n}\n")
        self.assertEqual(self.problems(), ["Payments.releaseEnabled cannot be checked: ios/PraiseLineup/Purchase/Payments.swift holds no `static let releaseEnabled`"])


class Build(Fixture):
    """check_archive.build with a stand-in xcodebuild: the writers are the real release.IDS paths, as small scripts of a throwaway checkout."""

    def writers(self, body):
        for _, script, _, _ in check_archive.release.IDS:
            put(os.path.join(self.source, script), body.encode())

    class Done:
        def __init__(self, code):
            self.returncode = code

    def test_infisical_failing_stops_the_build_and_says_which_id(self):
        self.writers("echo 'GOOGLE_IOS_CLIENT_ID is empty in Infisical' >&2; exit 1\n")
        ran = []
        problems = check_archive.build(self.source, self.archive, "dd", runner=lambda *a, **k: ran.append(a) or self.Done(0))
        self.assertEqual(ran, [])
        self.assertEqual(len(problems), 1)
        self.assertIn("the Google client id could not be written from Infisical (GOOGLE_IOS_CLIENT_ID is empty in Infisical)", problems[0])

    def test_a_failed_xcodebuild_is_one_problem_and_the_archive_is_not_checked(self):
        self.writers("exit 0\n")
        problems = check_archive.build(self.source, self.archive, "dd", runner=lambda *a, **k: self.Done(65))
        self.assertEqual(problems, ["the unsigned Release archive failed to build (xcodebuild exit 65)"])

    def test_the_archive_is_built_unsigned_for_a_device_in_release(self):
        self.writers("exit 0\n")
        seen = []
        check_archive.build(self.source, self.archive, "dd", runner=lambda cmd, **k: seen.append(cmd) or self.Done(0))
        self.assertIn("CODE_SIGNING_ALLOWED=NO", seen[0])
        self.assertEqual(seen[0][seen[0].index("-destination") + 1], "generic/platform=iOS")
        self.assertEqual(seen[0][1], "archive")


class TheRealSource(unittest.TestCase):
    def test_this_repository_keeps_both_switches_off_and_the_release_entitlements_live(self):
        self.assertEqual(check_archive.check_switches(REPO), [])
        self.assertEqual([p for p in check_archive.check_live_server("/nonexistent.xcarchive", REPO) if "entitlements" in p], [])


if __name__ == "__main__":
    unittest.main()
