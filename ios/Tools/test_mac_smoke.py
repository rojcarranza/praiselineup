#!/usr/bin/env python3
"""Tests for mac_smoke.py's verdict: what fails a Mac smoke check, and what it says when this Mac cannot sign it.

Intent (PLS-1119, "I want you to start fixing praise lineup from my mac desktop so i can also app in my macbook, this should be
part of testing as well"): the check fails on the crash a Mac showed, on a launch that never finishes, and on a panel in the code
that no launch opened. The crash line is the one a Mac wrote when the Sign in panel stopped 0.3.0.

Intent (praiselineup issue 1290): a check that cannot sign says which part is missing, since one sentence for a missing, expired
or device-less profile and for a missing certificate does not say what to set up. The profiles are signed files of the shape
Apple's are, made here with a throwaway key in a scratch home, and `security` and `system_profiler` are stand-ins that print what
`find-identity` and the hardware report print: the Mac's keychain, profiles and device id are not read.

Intent (the Mac smoke check signs on the Mac that does the full run): the profile it takes lists that Mac, since macOS refuses to
open a copy signed with one that does not, and says so only at the launch. `--set-up` makes that profile through the owner's Apple
account, so it leaves the account alone on a Mac that can sign, and passes on Xcode's own reason when it cannot. `xcodebuild` is a
stand-in there: no account is reached.

Intent (the same check opens its copy on that Mac): macOS never starts an iPad app that lies in the temporary folder, and holds it with
no message, so the copy goes in a folder of the person's own.

No app is built, signed or launched. Run with: python3 ios/Tools/test_mac_smoke.py
"""

import datetime
import contextlib
import hashlib
import io
import json
import os
import plistlib
import subprocess
import sys
import tempfile
import unittest
from unittest import mock

import mac_smoke

CRASH = ("SwiftUICore/Environment+Objects.swift:34: Fatal error: No Observable object of type AccountModel found. "
         "A View.environmentObject(_:) for AccountModel may be missing as an ancestor of this view.")


class Verdict(unittest.TestCase):
    def test_a_fatal_error_fails_and_names_the_panel_being_opened(self):
        opened, problem = mac_smoke.judge(f"PL-SMOKE opening SignInSheet.swift:119 0\n{CRASH}\n")
        self.assertEqual(opened, set())
        self.assertIn("No Observable object of type AccountModel found", problem)
        self.assertIn("SignInSheet.swift:119", problem)

    def test_a_launch_that_never_finishes_fails(self):
        _, problem = mac_smoke.judge("PL-SMOKE opening SettingsScreen.swift:280 0\nPL-SMOKE opened SettingsScreen.swift:280\n")
        self.assertIsNotNone(problem)

    def test_a_finished_walk_passes_with_the_panels_it_drew(self):
        opened, problem = mac_smoke.judge("PL-SMOKE opening SettingsScreen.swift:280 0\nPL-SMOKE opened SettingsScreen.swift:280\nPL-SMOKE done\n")
        self.assertEqual((opened, problem), ({"SettingsScreen.swift:280"}, None))


class Coverage(unittest.TestCase):
    def sites(self, source):
        with tempfile.TemporaryDirectory() as folder:
            with open(os.path.join(folder, "SettingsScreen.swift"), "w") as f:
                f.write(source)
            return mac_smoke.panel_sites(folder)

    def test_a_new_panel_no_launch_opens_fails(self):
        sites = self.sites("body\n    .plSheet(isPresented: $handingOver) { HandOverSheet() }\n    // .plSheet( in a comment\n")
        self.assertEqual(list(sites), ["SettingsScreen.swift:2"])
        self.assertEqual(len(mac_smoke.coverage(sites, set(), {})), 1)
        self.assertEqual(mac_smoke.coverage(sites, {"SettingsScreen.swift:2"}, {}), [])

    def test_an_excused_panel_passes_and_a_stale_excuse_fails(self):
        sites = self.sites(".plFullScreenCover(isPresented: $showScanner) {\n")
        excused = {("SettingsScreen.swift", "$showScanner"): "a Mac has no document camera"}
        self.assertEqual(mac_smoke.coverage(sites, set(), excused), [])
        self.assertEqual(len(mac_smoke.coverage({}, set(), excused)), 1)


CERTIFICATE = b"the developer certificate a profile lists"
IDENTITY = hashlib.sha1(CERTIFICATE).hexdigest().upper()
THIS_MAC, AN_IPHONE = "00008132-000000000000001C", "00008150-000000000000002A"


def profile(app_id="ABCDE12345.*", devices=(AN_IPHONE, THIS_MAC), expires=datetime.datetime(2099, 1, 1)):
    fields = {"Entitlements": {"application-identifier": app_id}, "ExpirationDate": expires,
              "DeveloperCertificates": [CERTIFICATE], "TeamIdentifier": ["ABCDE12345"]}
    if devices:
        fields["ProvisionedDevices"] = list(devices)
    return fields


class CopyFolder(unittest.TestCase):
    def test_the_copy_is_not_in_the_temporary_folder(self):
        with tempfile.TemporaryDirectory() as home, mock.patch.dict(os.environ, {"HOME": home}):
            folder = mac_smoke.copy_folder()
            self.assertEqual(os.path.dirname(folder), os.path.join(home, "Library/Caches/PraiseLineup"))
            self.assertTrue(os.path.isdir(folder))


def stand_in(folder, name, prints, status=0):
    """A command that prints this and leaves `<name>.ran` beside itself."""
    path = os.path.join(folder, name)
    with open(path, "w") as out:
        out.write(f"#!/bin/sh\ntouch \"$0.ran\"\ncat <<'END'\n{prints}\nEND\nexit {status}\n")
    os.chmod(path, 0o755)


class Signing(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        folder = tempfile.TemporaryDirectory()
        cls.addClassCleanup(folder.cleanup)
        cls.key, cls.signer = os.path.join(folder.name, "key.pem"), os.path.join(folder.name, "signer.pem")
        subprocess.run(["openssl", "req", "-x509", "-newkey", "rsa:2048", "-nodes", "-subj", "/CN=test", "-days", "1",
                        "-keyout", cls.key, "-out", cls.signer], check=True, capture_output=True)

    @contextlib.contextmanager
    def mac(self, *profiles, identity=IDENTITY):
        """A scratch home with these profiles, and stand-ins for what reads this Mac; yields the home."""
        with tempfile.TemporaryDirectory() as home:
            folder = os.path.join(home, "Library/Developer/Xcode/UserData/Provisioning Profiles")
            os.makedirs(folder)
            for n, fields in enumerate(profiles):
                subprocess.run(["openssl", "smime", "-sign", "-binary", "-nodetach", "-outform", "der", "-signer", self.signer,
                                "-inkey", self.key, "-out", os.path.join(folder, f"{n}.provisionprofile")],
                               input=plistlib.dumps(fields), check=True, capture_output=True)
            found = f'  1) {identity} "Apple Development: A Person (ABCDE12345)"\n     1' if identity else "     0"
            stand_in(home, "security", f"{found} valid identities found")
            stand_in(home, "system_profiler", json.dumps(
                {"SPHardwareDataType": [{"_name": "hardware_overview", "chip_type": "Apple M4", "provisioning_UDID": THIS_MAC}]}))
            with mock.patch.dict(os.environ, {"HOME": home, "PATH": home + os.pathsep + os.environ["PATH"]}):
                yield home

    def signing(self, *profiles, **keychain):
        with self.mac(*profiles, **keychain):
            return mac_smoke.signing()

    def assert_reason(self, reason, *profiles, **keychain):
        with self.assertRaises(mac_smoke.NotRun) as raised:
            self.signing(*profiles, **keychain)
        self.assertEqual(str(raised.exception), reason)

    def test_no_profile_at_all(self):
        self.assert_reason("this Mac has no provisioning profile")

    def test_only_profiles_for_one_app_id(self):
        self.assert_reason("no provisioning profile is a wildcard one: each names one app id",
                           profile(app_id="ABCDE12345.com.rojcarranza.praiselineup"))

    def test_a_wildcard_profile_with_no_device(self):
        self.assert_reason("no wildcard provisioning profile lists a device, as a development profile does", profile(devices=()))

    def test_a_wildcard_profile_for_other_devices(self):
        self.assert_reason("no wildcard development profile lists this Mac", profile(devices=(AN_IPHONE,)))

    def test_an_expired_profile(self):
        self.assert_reason("every wildcard development profile has expired", profile(expires=datetime.datetime(2020, 1, 1)))

    def test_a_certificate_that_is_not_in_the_keychain(self):
        self.assert_reason("no Apple Development certificate in the keychain is one a wildcard development profile lists",
                           profile(), identity=None)

    def test_a_usable_profile_signs(self):
        certificate, _, _ = self.signing(profile(app_id="ABCDE12345.com.rojcarranza.praiselineup"), profile())
        self.assertEqual(certificate, IDENTITY)

    def set_up(self, *profiles):
        """(exit status, what it printed, whether Xcode was asked), with the refusal Xcode gave a Mac whose certificate had no key."""
        with self.mac(*profiles) as home, mock.patch.object(sys, "argv", ["mac_smoke.py", "--set-up"]), \
                contextlib.redirect_stdout(io.StringIO()) as printed:
            stand_in(home, "xcodebuild", "SmokeSetUp.xcodeproj: error: Your account already has an Apple Development signing certificate "
                     "for this machine, but its private key is not installed in your keychain.\n** BUILD FAILED **", status=65)
            return mac_smoke.main(), printed.getvalue(), os.path.exists(os.path.join(home, "xcodebuild.ran"))

    def test_set_up_leaves_the_account_alone_on_a_mac_that_can_sign(self):
        status, _, asked = self.set_up(profile())
        self.assertEqual((status, asked), (0, False))

    def test_set_up_passes_on_why_xcode_refused(self):
        status, printed, asked = self.set_up(profile(devices=(AN_IPHONE,)))
        self.assertEqual((status, asked), (1, True))
        self.assertIn("its private key is not installed in your keychain", printed)


if __name__ == "__main__":
    unittest.main()
