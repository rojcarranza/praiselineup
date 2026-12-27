#!/usr/bin/env python3
"""The Mac smoke check: the iPad app as a Mac runs it, every page and panel, failing on a crash.

PraiseLineup reaches a Mac as the unmodified iPad app ("Designed for iPad" on Apple silicon). There a panel does not get its
presenter's objects unless the app carries them, and the first read stops the app with "Fatal error" (PLS-922, and again on a Mac
still on 0.3.0). No simulator shows it, so this builds the app for the Mac, signs a copy, launches it once for each page in PAGES
with `-plSmoke` (ios/PraiseLineup/App/MacSmoke.swift opens the page's panels) and fails on a fatal error, a launch that does not
finish, or a `plSheet` or `plFullScreenCover` in the code that no launch opened and NOT_OPENED does not name.

    mac_smoke.py [--out FOLDER] [--app BUILT.app]
    mac_smoke.py --set-up

It signs with this Mac's Apple Development certificate and a wildcard development profile that lists this Mac, so it reads the login
keychain, and the app's windows show on the screen for some minutes. `--set-up` makes that profile, once on each Mac and again when it
expires: Xcode, through its Apple account, adds this Mac to the team's devices and makes the profile, and a certificate too on a Mac
that has none. On a Mac that can sign it changes nothing. The copy has a bundle id of its own, no entitlements and no server, so an
installed PraiseLineup and its data are not touched. macOS keeps the copy's data folder in ~/Library/Containers.

Exit status: 0 passed or set up, 1 failed, 3 not run (not an Apple silicon Mac, or no certificate or profile to sign with).
Stdlib only.
"""

import argparse
import base64
import datetime
import hashlib
import json
import os
import platform
import plistlib
import re
import shutil
import signal
import subprocess
import sys
import tempfile
import time

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
SOURCES = os.path.join(ROOT, "ios", "PraiseLineup")
PROJECT = os.path.join(ROOT, "ios", "PraiseLineup.xcodeproj")
MAC = "platform=macOS,arch=arm64,variant=Designed for iPad"
BUNDLE = "com.rojcarranza.praiselineup.macsmoke"
LSREGISTER = "/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister"
LAUNCH_LIMIT = 120
NOT_RUN = 3

JUST_ME = "justMe=1,own=3,ownSetlist=1"
GROUPS = "groups=2"
# Each launch: a name, the route, and the `-plState` that decides who the person is and what the page holds.
PAGES = [
    ("welcome", "welcome", ""),
    ("join", "join", ""),
    ("just-me-practice", "sunday", JUST_ME),
    ("just-me-practice-new", "sunday", "justMe=1"),
    ("just-me-library", "library", JUST_ME),
    ("just-me-library-empty", "library", "justMe=1"),
    ("just-me-groups", "team", JUST_ME),
    ("just-me-settings", "settings", JUST_ME),
    ("just-me-stage", "stage", JUST_ME),
    ("sunday", "sunday", ""),
    ("library", "library", ""),
    ("team", "team", ""),
    ("team-members", "team-members", ""),
    ("band-team", "team-members", "band=1"),
    ("schedule", "schedule", ""),
    ("lineup-editor", "lineup-editor", ""),
    ("lineup-song", "lineup-song-holy", ""),
    ("song", "song-holy", "spotify=demo,appleMusic=demo"),
    ("tools-metronome", "tools-metronome", ""),
    ("tools-tuner", "tools-tuner", "tuner=demo"),
    ("settings", "settings", ""),
    ("profile", "profile", ""),
    ("notifications", "notifications", ""),
    ("stage-focus", "stageFocus", ""),
    ("song-editor", "song-editor", ""),
    ("paste-chords", "paste-chords", ""),
    ("combine", "combine", ""),
    ("stage", "stage", ""),
    ("groups-lineup", "sunday", GROUPS),
    ("groups-groups", "team", GROUPS),
    ("groups-library", "library", GROUPS),
    ("guide", "sunday", "guide=1,announce=0"),
    ("new-releases", "sunday", "appleMusic=demo,announce=0,artistSong=1"),
    ("date-page", "date-smoke", "date=smoke"),
    ("event-page", "event-AAAAAAAA-0000-4000-8000-000000000001", "events=solo-leader"),
    ("church-events", "schedule", "events=solo-leader"),
    ("church-admin", "team-members", "events=solo-admin,offApp=Sam Mulder"),
    ("gallery", "gallery-navigation", ""),
]

# A panel no launch can open, by its file and a part of its line, with why. An entry that matches nothing fails the check.
NOT_OPENED = {
    ("LibraryScreen.swift", "$showScanner"): "a Mac has no document camera, so no button opens it",
    ("ImportReviewScreen.swift", "plSheet"): "the review comes up only for files a person picked",
    ("ImportReviewScreen.swift", "plFullScreenCover"): "the review comes up only for files a person picked",
    ("OwnerAdminScreen.swift", "admin: admin"): "the owner's page needs a server and the owner's sign-in",
}


def panel_sites(folder=SOURCES):
    """Every `plSheet` and `plFullScreenCover` call in the app, as `File.swift:line` -> the line's text."""
    sites = {}
    for directory, _, names in os.walk(folder):
        for name in sorted(names):
            if not name.endswith(".swift") or name == "Navigation.swift":
                continue
            with open(os.path.join(directory, name), encoding="utf-8") as source:
                for number, line in enumerate(source, 1):
                    code = line.split("//", 1)[0]
                    if re.search(r"(?<!func )\bpl(Sheet|FullScreenCover)\(", code):
                        sites[f"{name}:{number}"] = line.strip()
    return sites


def judge(log):
    """What one launch's standard error says: the panels it drew, and why it failed (None when it did not)."""
    opened = set(re.findall(r"^PL-SMOKE opened (\S+)$", log, re.M))
    fatal = re.search(r"Fatal error.*", log)
    if fatal:
        during = re.findall(r"^PL-SMOKE opening (\S+)", log, re.M)
        return opened, f"{fatal.group(0)}" + (f" (while opening {during[-1]})" if during else "")
    if not re.search(r"^PL-SMOKE done$", log, re.M):
        return opened, "the app ended or hung before the walk was done"
    return opened, None


def coverage(sites, opened, excused=NOT_OPENED):
    """The problems with what was opened: a panel no launch drew and `excused` does not name, or an entry that names no panel."""
    problems, used = [], set()
    for site, line in sorted(sites.items()):
        matches = [key for key in excused if site.startswith(key[0] + ":") and key[1] in line]
        used.update(matches)
        if site not in opened and not matches:
            problems.append(f"{site} was not opened: {line}")
    problems += [f"NOT_OPENED names no panel: {key}" for key in excused if key not in used]
    return problems


class NotRun(Exception):
    pass


def run(*command, **options):
    done = subprocess.run(command, capture_output=True, text=True, **options)
    if done.returncode != 0:
        raise RuntimeError(f"{command[0]} {command[1]} failed: {(done.stderr or done.stdout).strip()[-600:]}")
    return done.stdout


def this_mac():
    """The id a provisioning profile lists this Mac by, which is not its hardware UUID."""
    return json.loads(run("system_profiler", "SPHardwareDataType", "-json"))["SPHardwareDataType"][0].get("provisioning_UDID")


def signing():
    """(certificate hash, profile path, profile) for a development profile that covers any app id of the team and lists this Mac."""
    folder = os.path.expanduser("~/Library/Developer/Xcode/UserData/Provisioning Profiles")
    identities = set(re.findall(r"\b([0-9A-F]{40}) \"Apple Development", run("security", "find-identity", "-v", "-p", "codesigning")))
    profiles = []
    for name in sorted(os.listdir(folder)) if os.path.isdir(folder) else []:
        path = os.path.join(folder, name)
        done = subprocess.run(["openssl", "smime", "-inform", "der", "-verify", "-noverify", "-in", path], capture_output=True)
        if done.returncode == 0:
            profiles.append((path, plistlib.loads(done.stdout)))
    # One requirement after another, so the reason names the first that no profile meets: each asks for a different set-up step.
    if not profiles:
        raise NotRun("this Mac has no provisioning profile")
    profiles = [p for p in profiles if p[1].get("Entitlements", {}).get("application-identifier", "").endswith(".*")]
    if not profiles:
        raise NotRun("no provisioning profile is a wildcard one: each names one app id")
    profiles = [p for p in profiles if p[1].get("ProvisionedDevices")]
    if not profiles:
        raise NotRun("no wildcard provisioning profile lists a device, as a development profile does")
    mac = this_mac()
    # A development profile covers only the devices it lists, and neither `codesign` nor the build checks that.
    profiles = [p for p in profiles if mac in p[1]["ProvisionedDevices"]]
    if not profiles:
        raise NotRun("no wildcard development profile lists this Mac")
    profiles = [p for p in profiles if p[1]["ExpirationDate"] >= datetime.datetime.now()]
    if not profiles:
        raise NotRun("every wildcard development profile has expired")
    for path, profile in profiles:
        for certificate in profile.get("DeveloperCertificates", []):
            if hashlib.sha1(certificate).hexdigest().upper() in identities:
                return hashlib.sha1(certificate).hexdigest().upper(), path, profile
    raise NotRun("no Apple Development certificate in the keychain is one a wildcard development profile lists")


def empty_app(folder):
    """An Xcode project of one app with no capability: Xcode signs such an app with the team's wildcard profile, and one that has a
    capability, as PraiseLineup does, with a profile for its own app id."""
    with open(os.path.join(PROJECT, "project.pbxproj"), encoding="utf-8") as f:
        ours = dict(re.findall(r"(DEVELOPMENT_TEAM|IPHONEOS_DEPLOYMENT_TARGET) = ([\w.]+);", f.read()))
    with open(os.path.join(folder, "main.c"), "w") as f:
        f.write("int main(void) { return 0; }\n")
    settings = {"SDKROOT": "iphoneos", "TARGETED_DEVICE_FAMILY": "1,2", "SUPPORTS_MAC_DESIGNED_FOR_IPHONE_IPAD": "YES",
                "PRODUCT_NAME": "SmokeSetUp", "PRODUCT_BUNDLE_IDENTIFIER": BUNDLE, "GENERATE_INFOPLIST_FILE": "YES",
                "CODE_SIGN_STYLE": "Automatic", **ours}
    objects = {
        "project": {"isa": "PBXProject", "buildConfigurationList": "configurations", "mainGroup": "group", "targets": ["app"]},
        "configurations": {"isa": "XCConfigurationList", "buildConfigurations": ["debug"]},
        "debug": {"isa": "XCBuildConfiguration", "name": "Debug", "buildSettings": settings},
        "group": {"isa": "PBXGroup", "children": ["main", "product"], "sourceTree": "<group>"},
        "main": {"isa": "PBXFileReference", "lastKnownFileType": "sourcecode.c.c", "path": "main.c", "sourceTree": "<group>"},
        "product": {"isa": "PBXFileReference", "explicitFileType": "wrapper.application", "path": "SmokeSetUp.app",
                    "sourceTree": "BUILT_PRODUCTS_DIR"},
        "app": {"isa": "PBXNativeTarget", "name": "SmokeSetUp", "productType": "com.apple.product-type.application",
                "productReference": "product", "buildConfigurationList": "configurations", "buildPhases": ["sources"],
                "buildRules": [], "dependencies": []},
        "sources": {"isa": "PBXSourcesBuildPhase", "files": ["compiled"]},
        "compiled": {"isa": "PBXBuildFile", "fileRef": "main"},
    }
    project = os.path.join(folder, "SmokeSetUp.xcodeproj")
    os.mkdir(project)
    with open(os.path.join(project, "project.pbxproj"), "wb") as f:
        plistlib.dump({"archiveVersion": "1", "objectVersion": "56", "objects": objects, "rootObject": "project"}, f)
    return project


def set_up():
    """Makes this Mac able to sign, by having Xcode sign an empty app for it."""
    try:
        signing()
        print("Mac smoke check already set up: this Mac can sign it")
        return
    except NotRun as e:
        print(f"Asking Xcode for what is missing: {e}", flush=True)
    with tempfile.TemporaryDirectory(prefix="praiselineup-mac-smoke-set-up-") as folder:
        done = subprocess.run(
            ["xcodebuild", "-project", empty_app(folder), "-scheme", "SmokeSetUp", "-destination", MAC,
             "-derivedDataPath", os.path.join(folder, "derived"), "-allowProvisioningUpdates", "-allowProvisioningDeviceRegistration", "build"],
            capture_output=True, text=True)
    if done.returncode != 0:
        errors = sorted(set(re.findall(r"error: .*", done.stdout + done.stderr)))
        raise RuntimeError("Xcode could not sign for this Mac: " + ("; ".join(errors) or done.stderr.strip()[-600:]))
    signing()
    print("Mac smoke check set up: this Mac can sign it")


def build(folder):
    log = os.path.join(folder, "build.log")
    with open(log, "w") as out:
        done = subprocess.run(
            ["xcodebuild", "-project", PROJECT, "-scheme", "PraiseLineup", "-configuration", "Debug", "-destination", MAC,
             "-derivedDataPath", os.path.join(folder, "derived"), "CODE_SIGNING_ALLOWED=NO", "build"],
            stdout=out, stderr=subprocess.STDOUT)
    if done.returncode != 0:
        raise RuntimeError(f"the Mac build failed; see {log}")
    return os.path.join(folder, "derived", "Build", "Products", "Debug-iphoneos", "PraiseLineup.app")


def copy_folder():
    """A new folder for the signed copy. macOS (27.0.1) never starts an iPad app that lies in the temporary folder: the process stays
    before its first instruction and `open` still succeeds, so every page would run into LAUNCH_LIMIT."""
    caches = os.path.expanduser("~/Library/Caches/PraiseLineup")
    os.makedirs(caches, exist_ok=True)
    return tempfile.mkdtemp(prefix="mac-smoke-run-", dir=caches)


def wrap(built, folder):
    """A signed copy of the built app, laid out as macOS runs an iPad app."""
    certificate, profile_path, profile = signing()
    wrapper = os.path.join(folder, "PraiseLineupSmoke.app")
    shutil.rmtree(wrapper, ignore_errors=True)
    app = os.path.join(wrapper, "Wrapper", "PraiseLineup.app")
    shutil.copytree(built, app, symlinks=True)
    os.symlink("Wrapper/PraiseLineup.app", os.path.join(wrapper, "WrappedBundle"))
    for extensions in ("PlugIns", "Extensions", "Watch"):
        shutil.rmtree(os.path.join(app, extensions), ignore_errors=True)
    info_path = os.path.join(app, "Info.plist")
    with open(info_path, "rb") as f:
        info = plistlib.load(f)
    info["CFBundleIdentifier"] = BUNDLE
    # Links such as the invite's stay the installed app's.
    info.pop("CFBundleURLTypes", None)
    with open(info_path, "wb") as f:
        plistlib.dump(info, f)
    shutil.copy(profile_path, os.path.join(app, "embedded.mobileprovision"))
    team = profile["TeamIdentifier"][0]
    entitlements = os.path.join(folder, "entitlements.plist")
    with open(entitlements, "wb") as f:
        plistlib.dump({"application-identifier": f"{team}.{BUNDLE}", "com.apple.developer.team-identifier": team, "get-task-allow": True}, f)
    nested = []
    for directory, folders, names in os.walk(app):
        nested += [os.path.join(directory, n) for n in folders if n.endswith(".framework")]
        nested += [os.path.join(directory, n) for n in names if n.endswith(".dylib")]
    for code in sorted(nested, key=len, reverse=True):
        run("codesign", "--force", "--sign", certificate, code)
    run("codesign", "--force", "--sign", certificate, "--entitlements", entitlements, app)
    return wrapper


def run_name(wrapper):
    """Passed to every launch: macOS runs the app from a path of its own, so only its arguments say it is this run's."""
    return os.path.basename(os.path.dirname(wrapper))


def pids(wrapper):
    done = subprocess.run(["pgrep", "-f", re.escape(run_name(wrapper))], capture_output=True, text=True)
    return [int(p) for p in done.stdout.split()]


def stop(wrapper):
    for pid in pids(wrapper):
        try:
            os.kill(pid, 9)
        except ProcessLookupError:
            pass
    # LaunchServices still counts a killed copy for a moment, and `open` of the next page then fails with -10670.
    deadline = time.time() + 30
    while pids(wrapper) and time.time() < deadline:
        time.sleep(0.5)


def launch(wrapper, out, name, route, state):
    stderr, stdout = os.path.join(out, f"{name}.stderr.txt"), os.path.join(out, f"{name}.stdout.txt")
    for path in (stderr, stdout):
        open(path, "w").close()
    arguments = ["-ApplePersistenceIgnoreState", "YES", "-plDataRoot", f"smoke-{name}", "-plServer", "http://127.0.0.1:9", "-plRoute", route,
                 "-plSmoke", "-plSmokeShots",
                 "-plSmokeRun", run_name(wrapper)] + (["-plState", state] if state else [])
    # On a busy Mac `open` also answers -10810 or "No such file" for a launch that works a moment later; retried whatever it says.
    for attempt in range(5):
        try:
            run("open", "-n", "-g", "--stdout", stdout, "--stderr", stderr, wrapper, "--args", *arguments)
            break
        except RuntimeError as error:
            if attempt == 4:
                raise
            time.sleep(3)
    started = time.time()
    log = ""
    while time.time() - started < LAUNCH_LIMIT:
        time.sleep(1)
        with open(stderr, errors="replace") as f:
            log = f.read()
        if "Fatal error" in log or "\nPL-SMOKE done\n" in log or (time.time() - started > 15 and not pids(wrapper)):
            break
    stop(wrapper)
    with open(stderr, errors="replace") as f:
        log = f.read()
    with open(stdout, errors="replace") as f:
        for line in f:
            if line.startswith("PL-SMOKE-PNG "):
                _, picture, data = line.split()
                with open(os.path.join(out, f"{name}-{picture}.png"), "wb") as png:
                    png.write(base64.b64decode(data))
    os.remove(stdout)
    return judge(log)


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--out", help="where the logs and pictures go (a new temporary folder by default)")
    parser.add_argument("--app", help="an already built Designed for iPad PraiseLineup.app, instead of building one")
    parser.add_argument("--set-up", action="store_true", help="make this Mac able to sign the check, and stop")
    args = parser.parse_args()
    if platform.system() != "Darwin" or platform.machine() != "arm64":
        print("Mac smoke check not run: it needs an Apple silicon Mac")
        return NOT_RUN
    if args.set_up:
        try:
            set_up()
            return 0
        except (NotRun, RuntimeError) as e:
            print(f"Mac smoke check not set up: {e}")
            return NOT_RUN if isinstance(e, NotRun) else 1
    out = os.path.abspath(args.out or tempfile.mkdtemp(prefix="praiselineup-mac-smoke-"))
    os.makedirs(out, exist_ok=True)
    work = copy_folder()
    wrapper = None
    # The nightly run's time limit ends this with a TERM: the cleanup below still quits and unregisters the copy.
    signal.signal(signal.SIGTERM, lambda *_: sys.exit(1))
    try:
        signing()  # before the build, so a Mac that cannot sign says so at once
        built = args.app or build(out)
        wrapper = wrap(built, work)
        run(LSREGISTER, "-f", wrapper)
        opened, problems = set(), []
        for name, route, state in PAGES:
            drawn, problem = launch(wrapper, out, name, route, state)
            opened |= drawn
            print(f"{'FAIL' if problem else 'ok  '} {name}: {len(drawn)} panels" + (f": {problem}" if problem else ""), flush=True)
            if problem:
                problems.append(f"{name}: {problem}")
        sites = panel_sites()
        problems += coverage(sites, opened)
        print(f"{len(PAGES)} pages launched, {len(opened & set(sites))} of {len(sites)} panels opened; logs and pictures in {out}")
        for problem in problems:
            print(f"problem: {problem}")
        print("Mac smoke check failed" if problems else "Mac smoke check passed")
        return 1 if problems else 0
    except NotRun as e:
        print(f"Mac smoke check not run: {e}")
        return NOT_RUN
    finally:
        if wrapper:
            stop(wrapper)
            subprocess.run([LSREGISTER, "-u", wrapper], capture_output=True)
        shutil.rmtree(work, ignore_errors=True)


if __name__ == "__main__":
    sys.exit(main())
