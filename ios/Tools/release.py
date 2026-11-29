#!/usr/bin/env python3
"""Version, build number, change log, What's New text and release tags for the app (PLS-311 plan A, task 2).

The version lives in one place: MARKETING_VERSION and CURRENT_PROJECT_VERSION in ios/PraiseLineup.xcodeproj/project.pbxproj
(both targets inherit them). Every release step goes through this script, so a build number is never typed by hand.

  release.py status                    print the version, the build number and the last release tag
  release.py bump 1.0.0 [--build U.A]  set the version; the build number defaults to the next upload, written U.1
  release.py changelog [VERSION]       draft CHANGELOG.md's next section from the commit subjects since the last release tag
  release.py notes-check [VERSION]     check docs/release-notes/<VERSION>/en.txt and nl.txt exist and fit App Store Connect
  release.py tag [--release]           check everything, then tag this commit v<VERSION>-b<BUILD>; --release also tags v<VERSION>
  release.py upload [--release] [--override REASON]
                                       check everything, ask for the captain's yes, archive, upload to App Store Connect,
                                       then tag this commit and push the tag(s) to origin (the one step that uploads)

A build number is <upload>.<attempt>, like Infinitary's TestFlight builds (0.15.0 (21.1)): the upload counts every build
made for TestFlight, from 1 at the reset to 0.2.0, and keeps counting across versions (0.2.0 (1.1), 0.2.0 (2.1), 0.3.0 (3.1)).
The attempt is always 1. Upload 1 to 9999 and attempt 1 to 99 are the limits App Store Connect takes for CFBundleVersion.
Builds 1 and 352 stay under 0.1.0, as whole numbers. The upload options in ios/ExportOptions.plist tell Xcode not to change them.

`bump`, `tag` and `upload` run on `main`, or on `release/X.Y` (cut from the newest vX.Y.* tag, only when a released build needs
a fix that cannot wait; the fix merges to main first, then is copied onto the branch through the gate); on any other branch
they refuse, and on `release/X.Y` they refuse a version outside X.Y.Z.
`bump` takes the next upload number from the highest build tag on any branch, and refuses a number a tag already holds.
Only `upload` pushes, and only tags (.githooks/pre-push lets a push to origin through when every ref is refs/tags/v*).
`upload` builds only a commit the nightly full run passed (PLS-565 option B, piece 4): the nightly run writes `result` ("passed <commit>")
in its folder, and the commit being uploaded must be that commit or sit on top of it with nothing but release files changed (the
version, the Version row of docs/iphone-and-testflight.md, CHANGELOG.md, docs/release-notes). Otherwise it refuses. `PL_NIGHTLY_REMOTES` (ssh destinations, space separated), or else the file `remotes` in the nightly folder, lets the `result` of another Mac's nightly run, read over ssh, count too.
`upload --override "reason"` builds anyway after a second
typed "override" from the captain, and writes the reason into the tag's message.
`upload` asks "Upload ... ? Type yes" first and uploads nothing without a typed yes.
Before that yes, `upload` writes the Google and Spotify client ids and the TelemetryDeck app id from Infisical into this working copy
(the writer scripts in ios/Tools; the device installs run the first two), and stops if any cannot be read. After the archive it reads
the archived app's Info.plist and uploads nothing when any id is empty, removing that archive so the Organizer cannot offer it.
Run the tests with: python3 ios/Tools/test_release.py
"""

import argparse
import datetime
import os
import plistlib
import re
import shutil
import subprocess
import sys
import tempfile

PBXPROJ = "ios/PraiseLineup.xcodeproj/project.pbxproj"
CHANGELOG = "CHANGELOG.md"
NOTES_DIR = "docs/release-notes"
TESTFLIGHT_GUIDE = "docs/iphone-and-testflight.md"
# The guide's table line that names the build; every release commit rewrites it by hand, so only that line counts as release content.
GUIDE_VERSION_ROW = re.compile(r"^\| Version \|.*$", re.MULTILINE)
LANGUAGES = ("en", "nl")
NOTES_LIMIT = 4000  # App Store Connect's What's New and TestFlight's What to Test both stop at 4,000 characters.
RELEASE_TAG = re.compile(r"^v(\d+)\.(\d+)\.(\d+)$")
BUILD_TAG = re.compile(r"^v(\d+\.\d+\.\d+)-b(\d+\.\d+)$")
RELEASE_BRANCH = re.compile(r"^release/(\d+\.\d+)$")
NIGHTLY_HOME = os.environ.get("PL_NIGHTLY_HOME") or os.path.expanduser("~/Library/Application Support/PraiseLineup/nightly")
# ssh destinations (space separated, such as "ci@build-mac") of other Macs whose nightly run may cover an upload: their `result` files
# are read over ssh, in the same folder as here. They come from PL_NIGHTLY_REMOTES, which wins when set, else from the `remotes` file
# in the nightly folder (so the Mac that cuts releases keeps them without an environment variable). Neither, nothing is run.
def read_nightly_remotes(home, environ=None):
    """The ssh destinations to read, from PL_NIGHTLY_REMOTES when it is set (even empty: no remote), else from the file `remotes` in
    the nightly folder, one destination or more on a line, blank lines and `#` comments ignored. No file, nothing is read."""
    environ = os.environ if environ is None else environ
    if "PL_NIGHTLY_REMOTES" in environ:
        return environ["PL_NIGHTLY_REMOTES"].split()
    try:
        with open(os.path.join(home, "remotes")) as f:
            return [word for line in f for word in line.split("#", 1)[0].split()]
    except OSError:
        return []


NIGHTLY_REMOTES = read_nightly_remotes(NIGHTLY_HOME)
REMOTE_RUNS = '"$HOME/Library/Application Support/PraiseLineup/nightly/runs"'
SSH_DESTINATION = re.compile(r"^[A-Za-z0-9_][A-Za-z0-9_.@:-]*$")
FULL_COMMIT = re.compile(r"^[0-9a-f]{40}$")
ARCHIVE_SCHEME = "PraiseLineup"
PROJECT = "ios/PraiseLineup.xcodeproj"
EXPORT_OPTIONS = "ios/ExportOptions.plist"
ARCHIVES = os.path.expanduser("~/Library/Developer/Xcode/Archives")
# The ids only Infisical holds, which a clean clone lacks: each writer puts one into a git-ignored ios/Config/*.local.xcconfig, which
# the build reads into the app's Info.plist key. A build with an empty id still builds, without the feature named last.
IDS = (("Google client id", "ios/Tools/write_google_config.sh", "PLGoogleClientID", "Sign in with Google"),
       ("Spotify client id", "ios/Tools/write_spotify_config.sh", "PLSpotifyClientID", "the in-app Spotify player"),
       ("TelemetryDeck app id", "ios/Tools/write_telemetrydeck_config.sh", "PLTelemetryDeckAppID", "the anonymous usage signals"))
ARCHIVED_INFO = "Products/Applications/PraiseLineup.app/Info.plist"
SEMVER = re.compile(r"^\d+\.\d+\.\d+$")
# A build number is <upload>.<attempt>: the upload counts every build made for upload since the reset, across versions;
# the attempt is always 1. The limits are the ones App Store Connect takes for CFBundleVersion.
BUILD = re.compile(r"^([1-9]\d{0,3})\.([1-9]\d?)$")
SUBJECT = re.compile(r"^(?P<type>[a-z]+)(?:\((?P<scope>[^)]*)\))?(?P<bang>!)?: (?P<summary>.+)$")
# Which commit types reach the change log, under which heading. Chores, docs, tests, refactors and gate fixes do not.
SECTIONS = (("breaking", "Changed (breaking)"), ("feat", "Added"), ("fix", "Fixed"), ("perf", "Improved"))
# Scopes that only change how the project is built, gated or installed on the developer's own devices.
BUILD_SCOPES = {"gate", "ci", "e2e", "install", "nightly", "tools"}
UNRELEASED = "## [Unreleased]"
HEADER = ("# Change log\n\nEvery version of the PraiseLineup app, newest first. Each section is drafted by "
          "`ios/Tools/release.py changelog` from the commit subjects and then edited by hand.\n\n")


class ReleaseError(Exception):
    pass


def read(path):
    with open(path) as f:
        return f.read()


def write(path, text):
    with open(path, "w") as f:
        f.write(text)


def git(root, *args):
    done = subprocess.run(["git", *args], cwd=root, capture_output=True, text=True)
    if done.returncode != 0:
        raise ReleaseError(f"git {' '.join(args)} failed: {done.stderr.strip()}")
    return done.stdout


def root_of(path):
    return subprocess.run(["git", "rev-parse", "--show-toplevel"], capture_output=True, text=True, check=True,
                          cwd=path).stdout.strip()


def read_version(root):
    text = read(os.path.join(root, PBXPROJ))
    versions = set(re.findall(r"MARKETING_VERSION = ([^;]+);", text))
    builds = set(re.findall(r"CURRENT_PROJECT_VERSION = ([^;]+);", text))
    if len(versions) != 1 or len(builds) != 1:
        raise ReleaseError(f"{PBXPROJ} must hold exactly one version and one build number, found {sorted(versions)} and {sorted(builds)}")
    return versions.pop().strip(), builds.pop().strip()


def build_key(build):
    """(upload, attempt) of a dotted build number; None for a whole number from before the reset."""
    m = BUILD.match(build)
    return (int(m[1]), int(m[2])) if m else None


def version_key(version):
    return tuple(int(part) for part in version.split("."))


def with_version(text, version, build):
    text = re.sub(r"(MARKETING_VERSION = )[^;]+;", rf"\g<1>{version};", text)
    return re.sub(r"(CURRENT_PROJECT_VERSION = )[^;]+;", rf"\g<1>{build};", text)


def write_version(root, version, build):
    path = os.path.join(root, PBXPROJ)
    write(path, with_version(read(path), version, build))


def last_release_tag(root):
    tags = []
    for tag in git(root, "tag", "--merged", "HEAD").split():
        m = RELEASE_TAG.match(tag)
        if m:
            tags.append((tuple(int(g) for g in m.groups()), tag))
    return max(tags)[1] if tags else None


def build_tags(root):
    """Every build tag in the repository, on any branch: {(upload, attempt): tag}."""
    found = {}
    for tag in git(root, "tag").split():
        m = BUILD_TAG.match(tag)
        if m and build_key(m[2]):
            found[build_key(m[2])] = tag
    return found


def commit_subjects(root, since):
    rng = f"{since}..HEAD" if since else "HEAD"
    return [s for s in git(root, "log", "--format=%s", rng).splitlines() if s]


def draft_sections(subjects):
    """Group conventional commit subjects into change log headings, keeping git's newest-first order."""
    grouped = {name: [] for _, name in SECTIONS}
    for subject in subjects:
        m = SUBJECT.match(subject)
        if not m:
            continue
        if m["scope"] in BUILD_SCOPES:
            continue
        kind = "breaking" if m["bang"] else m["type"]
        heading = dict(SECTIONS).get(kind)
        if heading:
            grouped[heading].append(m["summary"].rstrip("."))
    return grouped


def render_section(version, date, grouped):
    lines = [f"## [{version}] - {date}", ""]
    for _, heading in SECTIONS:
        if grouped[heading]:
            lines += [f"### {heading}", ""] + [f"- {item}" for item in grouped[heading]] + [""]
    if len(lines) == 2:
        lines += ["- No changes people using the app would notice.", ""]
    return "\n".join(lines) + "\n"


def changelog_has(root, version):
    path = os.path.join(root, CHANGELOG)
    return os.path.exists(path) and re.search(rf"^## \[{re.escape(version)}\]", read(path), re.M) is not None


def cmd_changelog(root, version, date):
    if changelog_has(root, version):
        raise ReleaseError(f"{CHANGELOG} already has a section for {version}; edit it by hand")
    section = render_section(version, date, draft_sections(commit_subjects(root, last_release_tag(root))))
    path = os.path.join(root, CHANGELOG)
    text = read(path) if os.path.exists(path) else HEADER + UNRELEASED + "\n\n"
    if UNRELEASED not in text:
        raise ReleaseError(f"{CHANGELOG} has no '{UNRELEASED}' heading to put the new section under")
    write(path, text.replace(UNRELEASED + "\n", UNRELEASED + "\n\n" + section.rstrip("\n") + "\n", 1)
          .replace("\n\n\n", "\n\n"))
    return section


def check_notes(root, version):
    problems = []
    for lang in LANGUAGES:
        rel = f"{NOTES_DIR}/{version}/{lang}.txt"
        path = os.path.join(root, rel)
        if not os.path.exists(path):
            problems.append(f"{rel} is missing")
            continue
        text = read(path).strip()
        if not text:
            problems.append(f"{rel} is empty")
        elif len(text) > NOTES_LIMIT:
            problems.append(f"{rel} is {len(text)} characters; App Store Connect takes {NOTES_LIMIT}")
    return problems


def check_branch(root, version=None):
    """A version, tag or upload comes from main, or from release/X.Y while a released build needs a fix that cannot wait.
    On release/X.Y the version must be X.Y.Z; cutting the branch at the newest vX.Y.* tag is the captain's step."""
    branch = git(root, "rev-parse", "--abbrev-ref", "HEAD").strip()
    if branch == "main":
        return branch
    m = RELEASE_BRANCH.match(branch)
    if not m:
        raise ReleaseError(f"releases come from main or release/X.Y only, not {branch!r}")
    if version is not None and not version.startswith(m[1] + "."):
        raise ReleaseError(f"{branch} holds only {m[1]}.Z versions, not {version}")
    return branch


def cmd_bump(root, version, build):
    check_branch(root, version)
    if not SEMVER.match(version):
        raise ReleaseError(f"{version!r} is not a version like 1.0.0")
    current_version, current = read_version(root)
    if version_key(version) < version_key(current_version):
        raise ReleaseError(f"{version} is below the current version {current_version}")
    own = build_key(current)
    held = build_tags(root)
    last = max([k for k in (own, max(held) if held else None) if k], default=None)  # a tag on another branch counts too
    if own is None and version == current_version:
        raise ReleaseError(f"{version} holds the whole-number build {current}; the dotted builds start under a new version")
    wanted = build if build is not None else f"{last[0] + 1 if last else 1}.1"
    if build_key(wanted) is None or build_key(wanted)[1] != 1:
        raise ReleaseError(f"{wanted!r} is not a build number like 3.1 (upload 1 to 9999, then .1)")
    if build_key(wanted) in held:
        raise ReleaseError(f"build {wanted} is already held by tag {held[build_key(wanted)]}")
    if last and build_key(wanted) <= last:
        raise ReleaseError(f"build {wanted} does not rise above the current build {current}"
                           + (f" or the highest build tag {held[max(held)]}" if held and max(held) > (own or (0, 0)) else ""))
    write_version(root, version, wanted)
    return version, wanted


def tag_names(version, build, release):
    return [f"v{version}-b{build}"] + ([f"v{version}"] if release else [])


def check_ready(root, release):
    """Everything a build needs before it is tagged or uploaded; returns (version, build, tags)."""
    version, build = read_version(root)
    check_branch(root, version)
    problems = check_notes(root, version)
    if not changelog_has(root, version):
        problems.append(f"{CHANGELOG} has no section for {version}")
    if git(root, "status", "--porcelain").strip():
        problems.append("the working copy has uncommitted changes; commit them first so the tag names the build")
    if build_key(build) is None:
        problems.append(f"build {build} is not a dotted upload.attempt number; bump to one first")
    if problems:
        raise ReleaseError("not ready:\n- " + "\n- ".join(problems))
    tags = tag_names(version, build, release)
    existing = [t for t in tags if t in git(root, "tag").split()]
    if existing:
        raise ReleaseError(f"tag {existing[0]} already exists; bump the build number first")
    held = build_tags(root).get(build_key(build))
    if held:
        raise ReleaseError(f"build {build} is already held by tag {held}; bump the build number first")
    return version, build, tags


def cmd_tag(root, release):
    version, build, tags = check_ready(root, release)
    for tag in tags:
        git(root, "tag", "-a", tag, "-m", f"PraiseLineup {version} ({build})")
    return tags


def run(cmd, cwd, tee=True):
    """Run a command, echoing its output as it comes; returns (exit code, output)."""
    try:
        proc = subprocess.Popen(cmd, cwd=cwd, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
    except FileNotFoundError:
        raise ReleaseError(f"{cmd[0]} was not found; nothing was built or uploaded")
    lines = []
    for line in proc.stdout:
        lines.append(line)
        if tee:
            sys.stdout.write(line)
    return proc.wait(), "".join(lines)


def is_release_change(root, commit, path):
    """A change a release commit may make on top of a commit the nightly run passed: the version, the change log, the notes."""
    if path == PBXPROJ:
        before, after = (git(root, "show", f"{rev}:{PBXPROJ}") for rev in (commit, "HEAD"))
        return with_version(before, "", "") == with_version(after, "", "")
    if path == TESTFLIGHT_GUIDE:
        before, after = (git(root, "show", f"{rev}:{TESTFLIGHT_GUIDE}") for rev in (commit, "HEAD"))
        return GUIDE_VERSION_ROW.sub("", before) == GUIDE_VERSION_ROW.sub("", after)
    return path == CHANGELOG or path.startswith(NOTES_DIR + "/")


def passed_commit(text):
    """The commit in a `result` file that reads "passed <full commit>"; None for anything else."""
    try:
        status, commit = text.split()
    except ValueError:
        return None
    return commit if status == "passed" and FULL_COMMIT.match(commit) else None


def nightly_passed_commits(home):
    """Every commit a full nightly run passed, from the `result` files in its runs folder."""
    found = []
    runs = os.path.join(home, "runs")
    for name in sorted(os.listdir(runs)) if os.path.isdir(runs) else []:
        try:
            commit = passed_commit(read(os.path.join(runs, name, "result")))
        except OSError:
            continue
        if commit:
            found.append(commit)
    return found


def remote_passed_commits(destination):
    """Every commit a full nightly run passed on another Mac, read over ssh (keys only, never a prompt). A Mac that cannot be
    reached, or a destination that is not a plain ssh destination, covers nothing."""
    if not SSH_DESTINATION.match(destination):
        print(f"ignoring PL_NIGHTLY_REMOTES entry {destination!r}: not an ssh destination", file=sys.stderr)
        return []
    try:
        done = subprocess.run(["ssh", "-n", "-o", "BatchMode=yes", "-o", "ConnectTimeout=15", "--", destination,
                               f'for f in {REMOTE_RUNS}/*/result; do cat "$f"; done'],
                              capture_output=True, text=True, timeout=60)
    except (OSError, subprocess.TimeoutExpired) as e:
        print(f"could not read the nightly results of {destination}: {e}", file=sys.stderr)
        return []
    if done.returncode != 0:
        print(f"reading the nightly results of {destination} failed (ssh exit {done.returncode}): {done.stderr.strip()}", file=sys.stderr)
    return [c for c in map(passed_commit, done.stdout.splitlines()) if c]


def nightly_cover(root, home, remotes=()):
    """The commit of a passing nightly run, here or on one of the `remotes`, that covers HEAD: HEAD itself, or an ancestor with
    only release files changed since."""
    passed = nightly_passed_commits(home)
    for destination in remotes:
        passed += remote_passed_commits(destination)
    for commit in reversed(passed):
        known = subprocess.run(["git", "merge-base", "--is-ancestor", commit, "HEAD"], cwd=root, capture_output=True)
        if known.returncode != 0:
            continue
        changed = git(root, "diff", "--name-only", f"{commit}..HEAD").split()
        if all(is_release_change(root, commit, f) for f in changed):
            return commit
    return None


def infisical_said(output, code):
    """The one line of a failed Infisical command, or of a writer around it, that says why. Infisical CLI 0.45.15 ends a request its
    server refused with a line pointing to its support chat, after the line `Message: <reason>`, and puts a refused machine login's
    reason inside one long line as [message="<reason>"]; otherwise the last line says why. None of these holds a value."""
    lines = output.strip().splitlines()
    for line in reversed(lines):
        if line.startswith("Message: "):
            return line[len("Message: "):]
        found = re.search(r'\[message="([^"]*)"\]', line)
        if found:
            return found.group(1)
    return lines[-1] if lines else f"exit {code}"


def write_ids(root, env=None):
    """Write each id from Infisical into the working copy the archive builds. The writers put the id straight into its file and print
    only the file's name; when one fails, its message is Infisical's or the writer's own, which holds no id. `env` is the writers'
    environment (the nightly gives its own Infisical token this way, check_archive.py); None is this process's."""
    for name, script, _, _ in IDS:
        done = subprocess.run(["sh", os.path.join(root, script)], cwd=root, stdin=subprocess.DEVNULL, capture_output=True, text=True,
                              env=env)
        if done.returncode != 0:
            said = infisical_said(done.stderr.strip() or done.stdout, done.returncode)
            raise ReleaseError(f"the {name} could not be written from Infisical ({said}); nothing was built or uploaded. "
                               "Sign in with `infisical login` if it is signed out, or set the key in Infisical if it is empty there "
                               "(docs/SECRETS.md), then run upload again.")


def empty_ids(archive):
    """The (Info.plist key, feature) of each id that is empty or missing in the archived app."""
    try:
        with open(os.path.join(archive, ARCHIVED_INFO), "rb") as f:
            info = plistlib.load(f)
    except (OSError, plistlib.InvalidFileException) as e:
        raise ReleaseError(f"the archive holds no readable app Info.plist ({e}); nothing was uploaded and nothing was tagged")
    return [(key, feature) for _, _, key, feature in IDS if not str(info.get(key) or "").strip()]


def listed(words, last):
    """`a`, `a and b`, `a, b and c`, with `last` ("and" or "or") before the final word."""
    return words[0] if len(words) == 1 else f"{', '.join(words[:-1])} {last} {words[-1]}"


def cmd_upload(root, release, confirm, runner=run, archives=ARCHIVES, nightly_home=NIGHTLY_HOME, override=None,
               confirm_override=None, nightly_remotes=NIGHTLY_REMOTES):
    """Archive into Xcode's Archives folder, upload, and only after "Upload succeeded" tag and push.
    `confirm` is asked once, before anything is built."""
    version, build, tags = check_ready(root, release)
    head = git(root, "rev-parse", "HEAD").strip()
    covered = nightly_cover(root, nightly_home, nightly_remotes)
    tag_message = f"PraiseLineup {version} ({build}), uploaded"
    if covered:
        tag_message += f"; nightly full run passed on {covered[:8]}"
    else:
        if not override:
            remotes_hint = f"; also read over ssh from {', '.join(nightly_remotes)}" if nightly_remotes else ""
            raise ReleaseError(f"no passing nightly full run covers {head[:8]}: nothing was built or uploaded. Build from a commit "
                               f"the nightly run passed (read its result in {nightly_home}/latest/summary.md{remotes_hint}), or ask the captain "
                               "to allow it and run upload --override \"reason\".")
        if confirm_override is None or not confirm_override(head[:8], override):
            raise ReleaseError("the override was not confirmed; nothing was built or uploaded")
        tag_message += f"; override by the captain, no passing nightly full run on {head[:8]}: {override}"
    write_ids(root)
    if not confirm(version, build):
        raise ReleaseError("not confirmed; nothing was built or uploaded")
    day = os.path.join(archives, datetime.date.today().isoformat())
    os.makedirs(day, exist_ok=True)
    archive = os.path.join(day, f"PraiseLineup {version} ({build}).xcarchive")
    work = tempfile.mkdtemp(prefix="praiselineup-upload-")
    try:
        code, _ = runner(["xcodebuild", "archive", "-project", PROJECT, "-scheme", ARCHIVE_SCHEME,
                          "-destination", "generic/platform=iOS", "-archivePath", archive, "-allowProvisioningUpdates"], root)
        if code != 0:
            raise ReleaseError(f"the archive failed (exit {code}); nothing was uploaded and nothing was tagged")
        empty = empty_ids(archive)
        if empty:
            shutil.rmtree(archive, ignore_errors=True)
            keys, features = [k for k, _ in empty], [f for _, f in empty]
            raise ReleaseError(f"the archived app's {listed(keys, 'and')} {'is' if len(keys) == 1 else 'are'} empty, so it would ship without "
                               f"{listed(features, 'or')}; nothing was uploaded and nothing was tagged, and the archive was removed. "
                               "Check ios/Config/*.local.xcconfig and the app's Info.plist keys, then run upload again.")
        code, out = runner(["xcodebuild", "-exportArchive", "-archivePath", archive, "-exportOptionsPlist", EXPORT_OPTIONS,
                            "-exportPath", work, "-allowProvisioningUpdates"], root)
        if code != 0 or "Upload succeeded" not in out:
            raise ReleaseError(f"the upload did not report 'Upload succeeded' (exit {code}); nothing was tagged. "
                               "Check App Store Connect before trying again: the build may have arrived.")
    finally:
        shutil.rmtree(work, ignore_errors=True)
    for tag in tags:
        git(root, "tag", "-a", tag, "-m", tag_message)
    done, err = push_tags(root, tags)
    if not done:
        raise ReleaseError(f"uploaded and tagged {', '.join(tags)}, but the push failed: {err}\n"
                           f"Push them with: git push origin " + " ".join(f"refs/tags/{t}" for t in tags))
    return tags


def push_tags(root, tags):
    done = subprocess.run(["git", "push", "origin", *[f"refs/tags/{t}" for t in tags]], cwd=root,
                          capture_output=True, text=True)
    return done.returncode == 0, done.stderr.strip()


def ask_yes(version, build):
    try:
        answer = input(f"Upload PraiseLineup {version} ({build}) to App Store Connect from this commit? Type yes: ")
    except EOFError:
        raise ReleaseError("no answer could be read (stdin is closed); nothing was built or uploaded")
    return answer.strip().lower() == "yes"


def ask_override(commit, reason):
    try:
        answer = input(f"No passing nightly full run covers {commit}. Reason given: {reason!r}. Upload anyway, with the reason in the tag? Type override: ")
    except EOFError:
        raise ReleaseError("no answer could be read (stdin is closed); nothing was built or uploaded")
    return answer.strip().lower() == "override"


def main(argv=None):
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    sub = p.add_subparsers(dest="cmd", required=True)
    sub.add_parser("status")
    b = sub.add_parser("bump")
    b.add_argument("version")
    b.add_argument("--build")
    c = sub.add_parser("changelog")
    c.add_argument("version", nargs="?")
    n = sub.add_parser("notes-check")
    n.add_argument("version", nargs="?")
    t = sub.add_parser("tag")
    t.add_argument("--release", action="store_true")
    u = sub.add_parser("upload")
    u.add_argument("--release", action="store_true")
    u.add_argument("--override", metavar="REASON")
    args = p.parse_args(argv)
    root = root_of(os.getcwd())
    try:
        if args.cmd == "status":
            version, build = read_version(root)
            print(f"PraiseLineup {version} ({build}); last release tag: {last_release_tag(root) or 'none'}")
        elif args.cmd == "bump":
            version, build = cmd_bump(root, args.version, args.build)
            print(f"Set version {version}, build {build}.")
        elif args.cmd == "changelog":
            version = args.version or read_version(root)[0]
            print(cmd_changelog(root, version, datetime.date.today().isoformat()), end="")
            print(f"Drafted into {CHANGELOG}. Edit it, then write {NOTES_DIR}/{version}/en.txt and nl.txt.")
        elif args.cmd == "notes-check":
            version = args.version or read_version(root)[0]
            problems = check_notes(root, version)
            if problems:
                raise ReleaseError("\n".join(problems))
            print(f"What's New for {version} is ready in {', '.join(LANGUAGES)}.")
        elif args.cmd == "tag":
            tags = cmd_tag(root, args.release)
            print("Tagged " + ", ".join(tags) + ". Push them with: git push origin " + " ".join(f"refs/tags/{t}" for t in tags))
        elif args.cmd == "upload":
            tags = cmd_upload(root, args.release, ask_yes, override=args.override, confirm_override=ask_override)
            print("Uploaded, tagged and pushed " + ", ".join(tags) + ".")
    except ReleaseError as e:
        print(e, file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
