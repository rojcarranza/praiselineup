#!/usr/bin/env python3
"""Checks an archived PraiseLineup app for what a TestFlight build must carry (PLS-813, part 3).

  check_archive.py <the .xcarchive> <the source checkout it was built from>
  check_archive.py build <the source checkout> <the .xcarchive to make> <derived data folder>

The first prints one line a failed check and exits 1; it prints nothing and exits 0 when every check holds. The second is the full run's
stage: it writes the ids from Infisical into the checkout (release.write_ids, the step upload runs), signed in with the nightly's
own Infisical login when the nightly folder holds one (identity_env), makes the unsigned Release archive
(CODE_SIGNING_ALLOWED=NO, so it needs no certificate), then runs the first on it; every line it prints starts with `problem:`. The full run (nightly_ui_tests.sh) builds an
unsigned Release archive of each tested commit and runs this on it, so a build that would ship without its ids, its live server address,
its privacy manifest or an extension shows up the night it came in, not on upload day (0.2.1 and 0.2.2 shipped without the Google, Spotify
and TelemetryDeck ids). release.py upload runs the id check on its own archive too, through release.empty_ids.

An unsigned archive carries no entitlements, so the live address is read from two places: the app's binary, and the Release entitlements
file the Release configuration signs with. The two payment and library switches are Swift constants the compiler folds away, so they are
read from the source the archive was built from.
Run the tests with: python3 ios/Tools/test_check_archive.py
"""

import os
import plistlib
import re
import shutil
import subprocess
import sys

# The full run starts this with python3 -I, which leaves the script's own folder off the path.
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import release  # noqa: E402

APP = "Products/Applications/PraiseLineup.app"
EXTENSIONS = ("PraiseLineupWidget", "PraiseLineupNotifications", "PraiseLineupShare")
LIVE_SERVER = "https://praiselineup.com"
TEST_DOMAIN = "test.praiselineup.com"
RELEASE_ENTITLEMENTS = "ios/PraiseLineup.Release.entitlements"
# Each switch that must be off in a build for the store: its file and the name the failure gives.
SWITCHES = (("ios/PraiseLineup/Purchase/Payments.swift", "Payments.releaseEnabled"),
            ("ios/PraiseLineup/Domain/LibraryHome.swift", "LibraryHome.releaseEnabled"))
SWITCH = re.compile(r"static\s+let\s+releaseEnabled\s*(?::\s*Bool\s*)?=\s*(\w+)")
# The nightly's own Infisical login (a machine identity with Universal Auth, read-only on the app's project), kept in the nightly folder
# as one KEY=value line for each of IDENTITY_KEYS, the names `infisical login --method=universal-auth` reads them under.
IDENTITY = "infisical-identity"
IDENTITY_KEYS = ("INFISICAL_UNIVERSAL_AUTH_CLIENT_ID", "INFISICAL_UNIVERSAL_AUTH_CLIENT_SECRET")
# Where the app's Infisical project lives (Infisical Cloud, EU). A person's sign-in remembers it; a token alone does not, and the
# command reaches the US instance unless told.
INFISICAL_DOMAIN = "https://eu.infisical.com"


def load_plist(path):
    try:
        with open(path, "rb") as f:
            return plistlib.load(f), None
    except (OSError, plistlib.InvalidFileException, ValueError) as e:
        return None, e


def check_ids(archive):
    try:
        empty = release.empty_ids(archive)
    except release.ReleaseError as e:
        return [str(e).split(";")[0]]
    return [f"the app's {key} is empty, so it would ship without {feature}" for key, feature in empty]


def check_live_server(archive, source):
    problems = []
    app = os.path.join(archive, APP)
    info, _ = load_plist(os.path.join(app, "Info.plist"))
    binary = os.path.join(app, (info or {}).get("CFBundleExecutable") or "PraiseLineup")
    try:
        with open(binary, "rb") as f:
            if LIVE_SERVER.encode() not in f.read():
                problems.append(f"the app's binary does not hold the live server address {LIVE_SERVER}")
    except OSError as e:
        problems.append(f"the app's binary cannot be read ({e})")
    entitlements, why = load_plist(os.path.join(source, RELEASE_ENTITLEMENTS))
    if entitlements is None:
        problems.append(f"{RELEASE_ENTITLEMENTS} cannot be read ({why})")
    else:
        domains = entitlements.get("com.apple.developer.associated-domains") or []
        if "applinks:praiselineup.com" not in domains or any(TEST_DOMAIN in d for d in domains):
            problems.append(f"{RELEASE_ENTITLEMENTS} must open invite links for praiselineup.com and not the test server; it names {domains}")
    return problems


def check_privacy_manifest(archive):
    path = os.path.join(archive, APP, "PrivacyInfo.xcprivacy")
    if not os.path.exists(path):
        return ["the app holds no PrivacyInfo.xcprivacy, which App Store Connect requires"]
    manifest, why = load_plist(path)
    if manifest is None:
        return [f"the app's PrivacyInfo.xcprivacy cannot be read ({why})"]
    missing = [k for k in ("NSPrivacyTracking", "NSPrivacyCollectedDataTypes") if k not in manifest]
    return [f"the app's PrivacyInfo.xcprivacy lacks {', '.join(missing)}"] if missing else []


def check_extensions(archive):
    problems = []
    for name in EXTENSIONS:
        appex = os.path.join(archive, APP, "PlugIns", f"{name}.appex")
        info, _ = load_plist(os.path.join(appex, "Info.plist"))
        if info is None:
            problems.append(f"the app does not embed the {name} extension")
        elif not os.path.isfile(os.path.join(appex, info.get("CFBundleExecutable") or name)):
            problems.append(f"the {name} extension holds no executable")
    return problems


def check_switches(source):
    problems = []
    for path, name in SWITCHES:
        try:
            with open(os.path.join(source, path)) as f:
                found = SWITCH.search(f.read())
        except OSError as e:
            problems.append(f"{name} cannot be checked: {path} cannot be read ({e})")
            continue
        if not found:
            problems.append(f"{name} cannot be checked: {path} holds no `static let releaseEnabled`")
        elif found.group(1) != "false":
            problems.append(f"{name} is {found.group(1)}; it must be false in a build for the store")
    return problems


def check(archive, source):
    """Every failed check of the archive, as one sentence each."""
    return (check_ids(archive) + check_live_server(archive, source) + check_privacy_manifest(archive)
            + check_extensions(archive) + check_switches(source))


def identity_env(nightly_home):
    """The environment the id writers run in, and the one problem stopping them. When the nightly folder holds IDENTITY, the nightly's
    own read-only Infisical login (docs/SECRETS.md), it is exchanged here for an access token, which the writers' `infisical secrets get`
    reads from INFISICAL_TOKEN, so no person's sign-in has to last: a person's Infisical session is never renewed, and once it expires
    the command waits for a browser sign-in nobody gives. The values go to `infisical` only in its environment, never on its command
    line, and the token only to the writers; neither is printed. Without the file it is (None, None): the writers use this Mac's own
    `infisical login`, as on a Mac a person signs in on."""
    path = os.path.join(nightly_home, IDENTITY)
    try:
        with open(path) as f:
            values = dict(line.strip().split("=", 1) for line in f if "=" in line)
    except FileNotFoundError:
        return None, None
    except OSError as e:
        return None, f"the nightly's Infisical login {path} cannot be read ({e.strerror})"
    missing = [key for key in IDENTITY_KEYS if not values.get(key)]
    if missing:
        return None, f"the nightly's Infisical login {path} has no {release.listed(missing, 'or')} line (docs/SECRETS.md)"
    env = dict(os.environ, INFISICAL_DOMAIN=INFISICAL_DOMAIN)
    try:
        done = subprocess.run(["infisical", "login", "--method=universal-auth", "--plain", "--silent"], stdin=subprocess.DEVNULL,
                              capture_output=True, text=True, env=dict(env, **{key: values[key] for key in IDENTITY_KEYS}))
    except OSError as e:
        return None, f"the nightly's Infisical login could not be used: infisical cannot be run ({e.strerror})"
    token = done.stdout.strip()
    if done.returncode != 0 or not token or "\n" in token:
        said = release.infisical_said(done.stderr, done.returncode)
        return None, f"Infisical refused the nightly's own login in {path} ({said}); check it in Infisical (docs/SECRETS.md)"
    env["INFISICAL_TOKEN"] = token
    return env, None


def build(source, archive, derived_data, nightly_home, runner=subprocess.run):
    """Make the unsigned Release archive of `source` and return the problems with it, as `check` does; the build's own failure is one.
    The ids come from Infisical through the nightly's own login in `nightly_home` when it is there (identity_env)."""
    env, problem = identity_env(nightly_home)
    if problem:
        return [problem]
    try:
        release.write_ids(source, env)
    except release.ReleaseError as e:
        said = str(e).split("; nothing was built")[0]
        if env is None:
            said += f"; this Mac has no {os.path.join(nightly_home, IDENTITY)}, the nightly's own Infisical login (docs/SECRETS.md)"
        return [said]
    shutil.rmtree(archive, ignore_errors=True)
    done = runner(["xcodebuild", "archive", "-project", os.path.join(source, release.PROJECT),
                   "-scheme", release.ARCHIVE_SCHEME, "-destination", "generic/platform=iOS", "-archivePath", archive,
                   "-derivedDataPath", derived_data, "CODE_SIGNING_ALLOWED=NO"], cwd=source)
    if done.returncode != 0:
        return [f"the unsigned Release archive failed to build (xcodebuild exit {done.returncode})"]
    return check(archive, source)


def main(argv):
    if len(argv) == 5 and argv[1] == "build":
        problems = build(argv[2], argv[3], argv[4], release.NIGHTLY_HOME)
        for p in problems:
            print(f"problem: {p}")
        return 1 if problems else 0
    if len(argv) != 3:
        print("usage: check_archive.py <the .xcarchive> <the source checkout it was built from>\n"
              "       check_archive.py build <the source checkout> <the .xcarchive to make> <derived data folder>", file=sys.stderr)
        return 2
    problems = check(argv[1], argv[2])
    for p in problems:
        print(p)
    return 1 if problems else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
