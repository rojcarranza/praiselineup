#!/usr/bin/env python3
"""Tests for ios/Tools/check_archive.py (PLS-813, part 3).

Intent (PLS-813's approved plan, part 3: "build the release version in every run"): 0.2.1 and 0.2.2 reached TestFlight without the
Google, Spotify and TelemetryDeck ids, found only after upload (PLS-794, PLS-804). The full run now archives each tested commit unsigned and
this checker reads the archive for the ids, the live server address, the privacy manifest, the three extensions and the switch
(Payments.releaseEnabled) that must be false in a store build.

The fixtures are throwaway folders laid out like the archive Xcode wrote for PraiseLineup 0.2.3 (Products/Applications/PraiseLineup.app
with PlugIns/*.appex) and the app's own Release entitlements and switch lines; the ids are stand-ins shaped like the real ones.

Intent (PLS-868): on the runner Mac every full run failed this stage, because it had no Infisical sign-in and nothing said so. The owner
chose a login of the nightly's own, a read-only Infisical machine identity kept in the nightly folder, which build exchanges for a token
before the id writers run. Those tests run the real writers against a stand-in `infisical` that gives Infisical CLI 0.45.15's own answers.
Intent (issue #1262): Domain became a local package, so the starter songs moved from the app's own resources into the resource bundle
of the package's StarterSongs target, read through Bundle.module; the archive check now looks for that bundle as it does for the chord
shapes.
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
        self.chords = os.path.join(self.app, "Frameworks", "ChordDiagrams.framework", check_archive.CHORD_BUNDLE)
        for name in check_archive.CHORD_RESOURCES:
            put(os.path.join(self.chords, name), b"{}")
        self.starter = os.path.join(self.app, check_archive.STARTER_BUNDLE)
        for name in check_archive.STARTER_RESOURCES:
            put(os.path.join(self.starter, name), b"{}")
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


class ChordResources(Fixture):
    def test_an_app_without_the_chord_bundle_fails(self):
        shutil.rmtree(self.chords)
        self.assertEqual(self.problems(), ["the app holds no ChordDiagrams_ChordDiagrams.bundle, so the chord diagrams find no shapes"])

    def test_a_bundle_without_the_ukulele_shapes_or_the_licence_names_them(self):
        os.remove(os.path.join(self.chords, "UkuleleShapes.json"))
        os.remove(os.path.join(self.chords, "chords-db-LICENSE.txt"))
        self.assertEqual(self.problems(), ["the app's ChordDiagrams_ChordDiagrams.bundle lacks UkuleleShapes.json, chords-db-LICENSE.txt"])

    def test_the_bundle_beside_the_app_binary_counts_too(self):
        shutil.move(self.chords, os.path.join(self.app, check_archive.CHORD_BUNDLE))
        self.assertEqual(self.problems(), [])


class StarterResources(Fixture):
    def test_an_app_without_the_starter_songs_bundle_fails(self):
        shutil.rmtree(self.starter)
        self.assertEqual(self.problems(), ["the app holds no Domain_StarterSongs.bundle, so the Songbook lists no songs"])

    def test_a_bundle_without_the_starter_songs_names_them(self):
        os.remove(os.path.join(self.starter, "StarterLibrary.json"))
        self.assertEqual(self.problems(), ["the app's Domain_StarterSongs.bundle lacks StarterLibrary.json"])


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

    def test_a_switch_the_checker_cannot_find_fails_instead_of_passing(self):
        path = os.path.join(self.source, "ios/PraiseLineup/Purchase/Payments.swift")
        put(path, b"enum Payments {\n    static var enabled: Bool { false }\n}\n")
        self.assertEqual(self.problems(), ["Payments.releaseEnabled cannot be checked: ios/PraiseLineup/Purchase/Payments.swift holds no `static let releaseEnabled`"])


class TestOnlyCode(Fixture):
    """Intent (PLS-1091 item 8): the seeds and stand-ins that put a church or a store into the app for pictures and tests compile only in Debug and
    the Speed build, so an archive that holds one was built with a condition it must never set. The fixture binary's bytes stand in for the
    names a real binary and its dSYM keep (a Swift symbol is its name with a length in front, such as `13seedTwoGroups`)."""

    def put_dsym(self, data):
        put(os.path.join(self.archive, check_archive.DSYM, "PraiseLineup.app.dSYM/Contents/Resources/DWARF/PraiseLineup"), data)

    def test_a_seed_in_the_app_binary_fails_and_names_it(self):
        put(os.path.join(self.app, "PraiseLineup"), b"\xcf\xfa\xed\xfe https://praiselineup.com $s12PraiseLineup5StoreC13seedTwoGroups3now")
        self.assertEqual(len(self.problems()), 1)
        self.assertIn("Products/Applications/PraiseLineup.app/PraiseLineup holds seedTwoGroups", self.problems()[0])

    def test_a_stand_in_in_the_dsym_fails_even_when_the_binary_is_stripped(self):
        self.put_dsym(b"\x00\x00FakeStorefront\x00DemoSpotifyWeb\x00")
        problems = self.problems()
        self.assertEqual(len(problems), 1)
        self.assertIn("holds DemoSpotifyWeb, FakeStorefront", problems[0])

    def test_a_name_across_two_reads_of_a_large_file_is_still_found(self):
        self.put_dsym(b"a" * ((8 << 20) - 5) + b"seedLargeChurch" + b"b" * 100)
        self.assertEqual(len(self.problems()), 1)

    def test_a_dsym_without_any_is_clean(self):
        self.put_dsym(b"Store startSampleBand SpotifyAccount StoreKitStorefront")
        self.assertEqual(self.problems(), [])


class Build(Fixture):
    """check_archive.build with a stand-in xcodebuild: the writers are the real release.IDS paths, as small scripts of a throwaway checkout."""

    def setUp(self):
        super().setUp()
        nightly = tempfile.TemporaryDirectory()
        self.addCleanup(nightly.cleanup)
        self.nightly = nightly.name

    def writers(self, body):
        for _, script, _, _ in check_archive.release.IDS:
            put(os.path.join(self.source, script), body.encode())

    class Done:
        def __init__(self, code):
            self.returncode = code

    def test_infisical_failing_stops_the_build_and_says_which_id(self):
        self.writers("echo 'GOOGLE_IOS_CLIENT_ID is empty in Infisical' >&2; exit 1\n")
        ran = []
        problems = check_archive.build(self.source, self.archive, "dd", self.nightly, runner=lambda *a, **k: ran.append(a) or self.Done(0))
        self.assertEqual(ran, [])
        self.assertEqual(len(problems), 1)
        self.assertIn("the Google client id could not be written from Infisical (GOOGLE_IOS_CLIENT_ID is empty in Infisical)", problems[0])
        self.assertNotIn("upload", problems[0])

    def test_a_failed_xcodebuild_is_one_problem_and_the_archive_is_not_checked(self):
        self.writers("exit 0\n")
        problems = check_archive.build(self.source, self.archive, "dd", self.nightly, runner=lambda *a, **k: self.Done(65))
        self.assertEqual(problems, ["the unsigned Release archive failed to build (xcodebuild exit 65)"])

    def test_the_archive_is_built_unsigned_for_a_device_in_release(self):
        self.writers("exit 0\n")
        seen = []
        check_archive.build(self.source, self.archive, "dd", self.nightly, runner=lambda cmd, **k: seen.append(cmd) or self.Done(0))
        self.assertIn("CODE_SIGNING_ALLOWED=NO", seen[0])
        self.assertEqual(seen[0][seen[0].index("-destination") + 1], "generic/platform=iOS")
        self.assertEqual(seen[0][1], "archive")


# Stand-ins shaped like a Universal Auth client id and secret and the access token Infisical gives for them, signed by no one.
CLIENT_ID = "7c3e1a52-9b0d-4f6e-8a21-3d5c7b9e0f14"
CLIENT_SECRET = "5f0c2e9a7b1d4c3e8f6a0b2d9c7e5a1f3b8d6c4e2a0f9b7d5c3e1a8f6b4d2c0e"  # secret-scan:allow; baseline:allow-secret
TOKEN = ("eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpZGVudGl0eUlkIjoic3RhbmQtaW4iLCJhdXRoVG9rZW5UeXBlIjoiYWNjZXNzVG9rZW4ifQ"  # secret-scan:allow
         ".c2lnbmVkIGJ5IG5vIG9uZSwgYSBzdGFuZC1pbg")
# Infisical CLI 0.45.15's own answers on stderr, read on a Mac on 29 November 2026 (colour codes and its menu left out): a machine login
# with a wrong secret, a request with a token the server will not take, and `secrets get` with nobody signed in and nobody to sign in.
REFUSED_LOGIN = ('error: unable to authenticate with universal auth [err=APIError: CallUniversalAuthLogin unsuccessful response '
                 '[POST https://eu.infisical.com/api/v1/auth/universal-auth/login] [status-code=401] [reqId=req-eu-1w9TzvnOxR99sl] '
                 '[message="Invalid credentials"]].\n\n'
                 "Check your credentials or verify you're using the correct domain. Current domain: https://eu.infisical.com\n")
REFUSED_TOKEN = ("Request: GET https://eu.infisical.com/api/v4/secrets?environment=dev&expandSecretReferences=true&includeImports=true"  # secret-scan:allow
                 "&includePersonalOverrides=true&projectId=4629619f-7f76-42b5-b5e7-b1d139449c3d&recursive=false&secretPath=%2F\n"
                 "Instance: https://eu.infisical.com\nRequest ID: req-eu-SsdaTp0h03zMCk\nResponse Code: 403 Forbidden\n"
                 "Message: The provided access token is malformed. Please use a valid token or generate a new one and try again.\n"
                 "Context: \n  Check your credentials or verify you're using the correct domain. Current domain: https://eu.infisical.com\n\n"
                 "  • To fetch all secrets\n\nIf this issue continues, get support at https://infisical.com/slack\n")
SIGNED_OUT = ("INF No valid login session found, triggering login flow\nerror: ^D\nUnable to parse domain url\n"
              "Failed to automatically trigger login flow. Please run [infisical login] manually to login.\n")
WRITTEN = {"Google.local.xcconfig": "PL_GOOGLE_CLIENT_ID", "Spotify.local.xcconfig": "PL_SPOTIFY_CLIENT_ID",
           "TelemetryDeck.local.xcconfig": "PL_TELEMETRYDECK_APP_ID"}
KEYS = {"GOOGLE_IOS_CLIENT_ID": IDS["PLGoogleClientID"], "SPOTIFY_CLIENT_ID": IDS["PLSpotifyClientID"],
        "TELEMETRYDECK_APP_ID": IDS["PLTelemetryDeckAppID"]}


class NightlyLogin(Fixture):
    """build in a throwaway checkout with the real writers (ios/Tools) and a stand-in `infisical` first on PATH, which no person has
    signed in to. It trades the stand-in identity for TOKEN when asked in the EU instance's environment, answers `secrets get` only for
    the token its server takes, and otherwise answers as Infisical does. It writes each command line it was given to `argv`."""

    def setUp(self):
        super().setUp()
        nightly = tempfile.TemporaryDirectory()
        self.addCleanup(nightly.cleanup)
        self.nightly = nightly.name
        root = os.path.dirname(os.path.dirname(TOOLS))
        for rel in ("ios/Tools/write_google_config.sh", "ios/Tools/write_spotify_config.sh", "ios/Tools/write_telemetrydeck_config.sh",
                    "ios/Tools/infisical_id.sh"):
            os.makedirs(os.path.dirname(os.path.join(self.source, rel)), exist_ok=True)
            shutil.copy2(os.path.join(root, rel), os.path.join(self.source, rel))
        os.makedirs(os.path.join(self.source, "ios", "Config"))
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.stand_in = folder.name
        for name, text in dict(KEYS, client_id=CLIENT_ID, client_secret=CLIENT_SECRET, token=TOKEN, refused_login=REFUSED_LOGIN,
                               refused_token=REFUSED_TOKEN, signed_out=SIGNED_OUT).items():
            put(os.path.join(folder.name, name), text.encode())
        script = os.path.join(folder.name, "infisical")
        put(script, f'''#!/bin/sh
d="{folder.name}"
printf '%s\\n' "$*" >> "$d/argv"
eu=no; [ "${{INFISICAL_DOMAIN:-}}" = https://eu.infisical.com ] && eu=yes
case $1 in
  login)
    [ $eu = yes ] && [ "${{INFISICAL_UNIVERSAL_AUTH_CLIENT_ID:-}}" = "$(cat "$d/client_id")" ] &&
      [ "${{INFISICAL_UNIVERSAL_AUTH_CLIENT_SECRET:-}}" = "$(cat "$d/client_secret")" ] && {{ cat "$d/token"; echo; exit 0; }}
    cat "$d/refused_login" >&2; exit 1 ;;
  secrets)
    [ -n "${{INFISICAL_TOKEN:-}}" ] || {{ cat "$d/signed_out" >&2; exit 1; }}
    [ $eu = yes ] && [ "$INFISICAL_TOKEN" = "$(cat "$d/token_taken")" ] && {{ cat "$d/$3"; echo; exit 0; }}
    cat "$d/refused_token" >&2; exit 1 ;;
esac
exit 2
'''.encode())
        os.chmod(script, 0o755)
        self.server_takes(TOKEN)
        old = os.environ["PATH"]
        os.environ["PATH"] = folder.name + os.pathsep + old
        self.addCleanup(os.environ.__setitem__, "PATH", old)
        self.identity = os.path.join(self.nightly, check_archive.IDENTITY)

    def server_takes(self, token):
        put(os.path.join(self.stand_in, "token_taken"), token.encode())

    def keep_identity(self, secret):
        put(self.identity, f"INFISICAL_UNIVERSAL_AUTH_CLIENT_ID={CLIENT_ID}\nINFISICAL_UNIVERSAL_AUTH_CLIENT_SECRET={secret}\n".encode())

    def build(self):
        self.ran = []
        return check_archive.build(self.source, self.archive, "dd", self.nightly, runner=lambda cmd, **k: self.ran.append(cmd) or Build.Done(65))

    def written(self):
        found = {}
        for name in WRITTEN:
            path = os.path.join(self.source, "ios", "Config", name)
            if os.path.exists(path):
                with open(path) as f:
                    found[name] = f.read()
        return found

    def command_lines(self):
        try:
            with open(os.path.join(self.stand_in, "argv")) as f:
                return f.read()
        except FileNotFoundError:
            return ""

    def test_the_nightly_s_own_login_writes_the_three_ids_with_nobody_signed_in(self):
        self.keep_identity(CLIENT_SECRET)
        problems = self.build()
        self.assertEqual(self.written(), {"Google.local.xcconfig": f"PL_GOOGLE_CLIENT_ID = {IDS['PLGoogleClientID']}\n",
                                          "Spotify.local.xcconfig": f"PL_SPOTIFY_CLIENT_ID = {IDS['PLSpotifyClientID']}\n",
                                          "TelemetryDeck.local.xcconfig": f"PL_TELEMETRYDECK_APP_ID = {IDS['PLTelemetryDeckAppID']}\n"})
        self.assertEqual(problems, ["the unsigned Release archive failed to build (xcodebuild exit 65)"])
        self.assertEqual(len(self.ran), 1)

    def test_the_login_s_secret_and_token_never_reach_a_command_line(self):
        self.keep_identity(CLIENT_SECRET)
        self.build()
        self.assertIn("login --method=universal-auth", self.command_lines())
        self.assertNotIn(CLIENT_SECRET, self.command_lines())
        self.assertNotIn(TOKEN, self.command_lines())

    def test_a_refused_login_is_one_problem_with_infisical_s_reason_and_nothing_is_built(self):
        self.keep_identity("0" * 64)
        problems = self.build()
        self.assertEqual(problems, [f"Infisical refused the nightly's own login in {self.identity} (Invalid credentials); check it in "
                                    "Infisical (docs/SECRETS.md)"])
        self.assertEqual((self.written(), self.ran), ({}, []))

    def test_a_token_infisical_will_not_take_names_infisical_s_reason_not_its_support_link(self):
        self.keep_identity(CLIENT_SECRET)
        self.server_takes("a token it gave before")
        problems = self.build()
        self.assertEqual(problems, ["the Google client id could not be written from Infisical (The provided access token is malformed. "
                                    "Please use a valid token or generate a new one and try again.)"])
        self.assertEqual((self.written(), self.ran), ({}, []))

    def test_without_the_nightly_s_own_login_a_signed_out_mac_says_where_the_login_belongs(self):
        problems = self.build()
        self.assertEqual(problems, ["the Google client id could not be written from Infisical (Failed to automatically trigger login flow. "
                                    f"Please run [infisical login] manually to login.); this Mac has no {self.identity}, the nightly's "
                                    "own Infisical login (docs/SECRETS.md)"])
        self.assertEqual((self.written(), self.ran), ({}, []))

    def test_an_identity_without_its_secret_says_which_line_is_missing(self):
        put(self.identity, f"INFISICAL_UNIVERSAL_AUTH_CLIENT_ID={CLIENT_ID}\n".encode())
        problems = self.build()
        self.assertEqual(problems, [f"the nightly's Infisical login {self.identity} has no INFISICAL_UNIVERSAL_AUTH_CLIENT_SECRET line "
                                    "(docs/SECRETS.md)"])
        self.assertEqual((self.command_lines(), self.ran), ("", []))


if __name__ == "__main__":
    unittest.main()
