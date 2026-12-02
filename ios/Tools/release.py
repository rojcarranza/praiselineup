#!/usr/bin/env python3
"""Release tags, build numbers, versions, change log and What's New text for the app (PLS-311 plan A; PLS-813 part 2: release the passed commit itself; PLS-879: whole build numbers and a proposed version).

A build is made from a commit the nightly full run passed, never from a release commit on top of it. `upload` makes a clean
clone of that commit (default: the newest passed commit on origin/main) in a temporary folder, stamps the build number into the
clone's project file only, writes the Google and Spotify client ids and the TelemetryDeck app id from Infisical into the clone,
archives the clone, uploads after the captain's yes (typed, or the --confirm text a login run is given) and tags that exact commit. The version is the one the commit's project
file holds (MARKETING_VERSION, the version main builds toward); `bump` changes it as an ordinary change through the gate, and a
release commit no longer exists. The checked-in CURRENT_PROJECT_VERSION is only a floor for the next build number: the real
number is the highest build tag plus one. What's New text merges ahead of time with the work and is read from origin/main (or
origin/release/X.Y); the change log is drafted after the upload, from the commits the build holds.

  release.py status                    print the checked-in version, the last release tag, the last build tag, the next build number
                                       and the version the commits since the last upload call for
  release.py status VERSION            list that version's tags with their commits and subjects, and the GitHub pages that browse each
                                       build and compare it with the build before (PLS-851 part 1: find a shipped build in one step)
  release.py fix-branch X.Y [--dry-run]
                                       make release/X.Y on GitHub at the line's newest App Store tag vX.Y.Z (its newest
                                       upload if the line never reached the App Store), for a fix to a released build that cannot
                                       wait (PLS-851 part 2). Run it only after the captain's yes on a card. It fetches origin's
                                       tags first, and refuses when they cannot be fetched, when no such tag is on origin, when
                                       origin/release/X.Y exists or when a newer line has its App Store tag
  release.py bump [VERSION]            set the version main builds toward (default: the proposed one; the build number is untouched);
                                       merge it through the gate
  release.py changelog VERSION         after an upload: draft CHANGELOG.md's section from the commits since the newest lower version's tag
  release.py notes-check [VERSION]     check docs/release-notes/<VERSION>/en.txt and nl.txt exist and fit App Store Connect, and that
                                       docs/app-store/review-notes.md describes every feature switch the code holds
  release.py upload [--commit SHA] [--version X.Y.Z] [--build N] [--release] [--override REASON] [--dry-run] [--confirm TEXT]
                                       check everything, ask for the captain's yes, archive a clean clone of SHA, upload to
                                       App Store Connect, then tag SHA and push the tag(s) to origin (the one step that uploads)

PLS-912, the upload without typing: the release login (release_login.py) is an Infisical machine login of its own, read-only on the
app's project and on a separate one that holds the App Store Connect team key (an Admin key, so Apple keeps the distribution
certificate). Infinitary's secret-approval card hands its two values and the key project's id to one upload run as
INFISICAL_UNIVERSAL_AUTH_CLIENT_ID, INFISICAL_UNIVERSAL_AUTH_CLIENT_SECRET and PL_ASC_INFISICAL_PROJECT_ID: the captain's tap. With them
the upload reads the ids and the key with that login only, signs and uploads with the key (-authenticationKeyPath, -ID, -IssuerID),
and takes --confirm "<version> (<build>) <commit>" in place of the typed yes, with " override: <reason>" added when --override is given
(that text is the override's confirmation too); it must match exactly, before any clone or Infisical call, and `upload --dry-run`
runs every check, prints the feature switches and that text, and builds nothing. Without the login a run is a hand run: the person's `infisical login`, Xcode's Apple
account and the typed yes, and --confirm is refused. The key's .p8 lives in the run's temporary folder, mode 600, until it ends.

A build number is one whole number, 7 in 0.3.0 (7): it counts every build made for TestFlight and keeps counting across versions
(0.2.0 (1), 0.2.1 (2), 0.3.0 (3)); App Store Connect takes 1 to 9999 and wants it to rise within a version. The upload options in
ios/ExportOptions.plist tell Xcode not to change it. The next number is one above the highest build tag on any branch (and the number the
commit's project file holds); tags before the whole numbers, such as v0.2.3-b6.1, count as their first number (6). `--build` takes only a
higher whole number that no tag holds. An upload that ended unclear gets no tag: check TestFlight, tag the commit by hand if the build
arrived, otherwise upload again with the same number.

A build testers have received closes its version: `upload` refuses a version at or below the newest version a tag the commit holds names, or at or below a tag of its X.Y line that the commit does not hold (an older commit, or a fix on release/X.Y beside a TestFlight upload of main), and a fix
is the next patch version with the next build number. `status` and `bump` propose the version from the commit subjects since the
newest build tag: a breaking change or a feat raises the middle number before 1.0.0, a fix or perf raises the last, and 1.0.0 is
always typed by hand. `upload` refuses a version below the proposal.

`upload` builds only a commit that is on origin/main, or on origin/release/X.Y for a version X.Y.Z (made by `fix-branch` from
the line's newest App Store tag vX.Y.Z, or its newest upload if the line never reached the App Store, only when a released build needs a fix that cannot wait; the fix merges to main first). While origin/release/X.Y
exists, a commit of main that is not on it cannot ship as X.Y.Z: main ships X.(Y+1).0 then. It also builds only a commit that the nightly full run passed itself
(PLS-565 option B, piece 4): the nightly run writes `result` ("passed <commit>") in its folder. A commit on top of a passed one,
even with release files only, is not covered. docs/release-notes/<version>/en.txt and nl.txt must already be on that branch's newest
commit (merged ahead, like any document). `PL_NIGHTLY_REMOTES` (ssh destinations, space separated), or else
the file `remotes` in the nightly folder, lets the `result` of another Mac's nightly run, read over ssh, count too.
`upload --override "reason"` builds anyway after a second typed "override" from the captain, and writes the reason into the tag's message.
`upload` asks "Upload ... ? Type yes" first and uploads nothing without a typed yes (or, in a login run, an exact --confirm). Every upload is a technical release (PLS-822): new
features ship switched off. Before the yes, `upload` lists the switches the commit holds and their state, and the tag's message names them;
it refuses when docs/app-store/review-notes.md has no text for one of them (App Store guideline 2.3.1).
Before that yes, `upload` writes the three ids into the clone (the writer scripts in ios/Tools), and stops if any cannot be read.
After the archive it reads the archived app's Info.plist and uploads nothing when any id is empty, removing that archive so the
Organizer cannot offer it. The clone is removed when the command ends.
Run the tests with: python3 ios/Tools/test_release.py and python3 ios/Tools/test_release_changelog.py
"""

import argparse
import datetime
import os
import plistlib
import re
import shutil
import signal
import subprocess
import sys
import tempfile

import release_login
from release_login import ReleaseError, infisical_said  # noqa: F401  (also read as release.ReleaseError and release.infisical_said)

PBXPROJ = "ios/PraiseLineup.xcodeproj/project.pbxproj"
CHANGELOG = "CHANGELOG.md"
NOTES_DIR = "docs/release-notes"
LANGUAGES = ("en", "nl")
REVIEW_NOTES = "docs/app-store/review-notes.md"
APP_SOURCE = "ios/PraiseLineup"
SWITCH_LINE = re.compile(r'static\s+let\s+(switchKey\s*=\s*"([^"]+)"|releaseEnabled\s*=\s*(true|false))')
TYPE_LINE = re.compile(r"^\s*(?:(?:public|private|fileprivate|internal|final)\s+)*(?:enum|struct|class)\s+(\w+)")
NOTES_LIMIT = 4000  # App Store Connect's What's New and TestFlight's What to Test both stop at 4,000 characters.
RELEASE_TAG = re.compile(r"^v(\d+)\.(\d+)\.(\d+)$")
MAJOR_MINOR = re.compile(r"^\d+\.\d+$")
BUILD_TAG = re.compile(r"^v(\d+\.\d+\.\d+)-b(\d+)(?:\.\d+)?$")  # v0.3.0-b7; v0.2.3-b6.1 is from before whole numbers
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
# A build number is one whole number that counts every build made for upload, across versions; 1 to 9999 is what App Store Connect
# takes. The checked-in number may still be a pre-whole-number one such as 6.1, which counts as 6.
BUILD = re.compile(r"^([1-9]\d{0,3})(?:\.\d+)?$")
SUBJECT = re.compile(r"^(?P<type>[a-z]+)(?:\((?P<scope>[^)]*)\))?(?P<bang>!)?: (?P<summary>.+)$")
# Which commit types reach the change log, under which heading. Chores, docs, tests, refactors and gate fixes do not.
SECTIONS = (("breaking", "Changed (breaking)"), ("feat", "Added"), ("fix", "Fixed"), ("perf", "Improved"))
# Scopes that only change how the project is built, gated or installed on the developer's own devices.
BUILD_SCOPES = {"gate", "ci", "e2e", "install", "nightly", "release"}
# `tools` names both the developer tools in ios/Tools and the app's Tools tab (the metronome), so the files a commit of that scope
# changes decide it: it counts only when it changes a file in a folder the app's targets build from (the project's synchronized
# folders, minus the test targets).
TOOLS_SCOPE = "tools"
APP_FOLDERS = ("ios/PraiseLineup/", "ios/PraiseLineupWidget/", "ios/PraiseLineupNotifications/", "ios/PraiseLineupShare/", "ios/Shared/")
UNRELEASED = "## [Unreleased]"
HEADER = ("# Change log\n\nEvery version of the PraiseLineup app, newest first. Each section is drafted by "
          "`ios/Tools/release.py changelog` from the commit subjects and then edited by hand.\n\n")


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


def parse_version(text):
    versions = set(re.findall(r"MARKETING_VERSION = ([^;]+);", text))
    builds = set(re.findall(r"CURRENT_PROJECT_VERSION = ([^;]+);", text))
    if len(versions) != 1 or len(builds) != 1:
        raise ReleaseError(f"{PBXPROJ} must hold exactly one version and one build number, found {sorted(versions)} and {sorted(builds)}")
    return versions.pop().strip(), builds.pop().strip()


def read_version(root):
    return parse_version(read(os.path.join(root, PBXPROJ)))


def read_version_at(root, commit):
    return parse_version(git(root, "show", f"{commit}:{PBXPROJ}"))


def build_key(build):
    """The whole build number; a dotted one from before whole numbers (6.1) counts as its first number. None for anything else."""
    m = BUILD.match(build)
    return int(m[1]) if m else None


def version_key(version):
    return tuple(int(part) for part in version.split("."))


def with_version(text, version, build):
    text = re.sub(r"(MARKETING_VERSION = )[^;]+;", rf"\g<1>{version};", text)
    return re.sub(r"(CURRENT_PROJECT_VERSION = )[^;]+;", rf"\g<1>{build};", text)


def write_version(root, version, build):
    path = os.path.join(root, PBXPROJ)
    write(path, with_version(read(path), version, build))


def version_tags(root, ref=None):
    """Every release and build tag, those `ref` holds when given: [(version key, build number, tag)], oldest first. A release tag
    counts as build 0 of its version (v0.2.3 and v0.2.3-b6.1 both name 0.2.3)."""
    found = []
    for tag in git(root, "tag", *(["--merged", ref] if ref else [])).split():
        if RELEASE_TAG.match(tag):
            found.append((version_key(tag[1:]), 0, tag))
        elif BUILD_TAG.match(tag) and build_key(BUILD_TAG.match(tag)[2]):
            found.append((version_key(BUILD_TAG.match(tag)[1]), build_key(BUILD_TAG.match(tag)[2]), tag))
    return sorted(found)


def last_release_tag(root, ref="HEAD"):
    """The highest vX.Y.Z tag that `ref` holds."""
    found = [t for _, build, t in version_tags(root, ref) if build == 0]
    return found[-1] if found else None


def newest_version_tag(root, ref):
    """(version key, tag) of the highest version that `ref` holds a tag for, release tags and build tags both."""
    found = version_tags(root, ref)
    return (found[-1][0], found[-1][2]) if found else None


def build_tags(root):
    """Every build tag in the repository, on any branch: {build number: tag}."""
    found = {}
    for tag in git(root, "tag").split():
        m = BUILD_TAG.match(tag)
        if m and build_key(m[2]):
            found[build_key(m[2])] = tag
    return found


def github_pages(root):
    """https://github.com/<owner>/<repo> for origin, whether origin is an ssh or an https address."""
    url = git(root, "remote", "get-url", "origin").strip()
    m = re.match(r"^(?:git@github\.com:|ssh://git@github\.com/|https://github\.com/)([^/]+/[^/]+?)(?:\.git)?/?$", url)
    if not m:
        raise ReleaseError(f"origin ({url}) is not a GitHub address, so there are no pages to link")
    return f"https://github.com/{m[1]}"


def replacing_version(root, major_minor):
    """The newest version of a newer X.Y than `major_minor` that has its App Store tag (vX.Y.Z), or None. A TestFlight upload
    (vX.Y.Z-bN) replaces nothing: App Store users still run the older line."""
    key = version_key(major_minor)
    newer = [v for v, build, _ in version_tags(root) if not build and v[:2] > key]
    return ".".join(str(n) for n in max(newer)) if newer else None


def fix_branch_lines(root, only=None):
    """One line for each origin/release/X.Y this clone holds (just `only`, when given): in use, or replaced by a newer version
    from main and so to delete."""
    lines = []
    for ref in git(root, "for-each-ref", "--format=%(refname:short)", "refs/remotes/origin/release/").split():
        major_minor = ref.removeprefix("origin/release/")
        if not MAJOR_MINOR.match(major_minor) or only not in (None, major_minor):
            continue
        newer = replacing_version(root, major_minor)
        lines.append(f"fix branch release/{major_minor}: " + (f"replaced by {newer} from main; delete it" if newer else "in use")
                     + " (deleted on GitHub already? run git fetch --prune origin)")
    return lines


def newest_fix_tag(root, major_minor):
    """The tag the fix branch for X.Y starts from: the newest App Store tag vX.Y.Z of that line, else (nothing of it reached the App
    Store) the newest upload of the newest X.Y.Z that has a tag, or None."""
    mine = [(v, build, t) for v, build, t in version_tags(root) if ".".join(map(str, v[:2])) == major_minor]
    released = [x for x in mine if not x[1]]
    found = released or mine
    return max(found)[2] if found else None


def github_api(root, args):
    done = subprocess.run(["gh-axi", "api", *args], cwd=root, capture_output=True, text=True)
    return done.returncode, (done.stdout + done.stderr).strip()


def cmd_fix_branch(root, major_minor, dry_run=False, api=github_api):
    """Fetch origin's tags, then make release/X.Y on GitHub at the line's newest App Store tag vX.Y.Z (its newest upload when the line never reached the App Store), then fetch it. The branch is made through GitHub's API because
    .githooks/pre-push refuses a branch push to origin the gate has not checked. Nothing is written when any refusal applies."""
    if not MAJOR_MINOR.match(major_minor):
        raise ReleaseError(f"{major_minor!r} is not a version line like 0.2; nothing was made")
    try:
        git(root, "fetch", "--quiet", "--tags", "origin")
    except ReleaseError as e:
        raise ReleaseError(f"origin's tags could not be fetched ({e}); nothing was made")
    tag = newest_fix_tag(root, major_minor)
    if tag is None:
        raise ReleaseError(f"no tag names a {major_minor}.Z version, so there is no shipped build to fix; nothing was made")
    newer = replacing_version(root, major_minor)
    if newer:
        raise ReleaseError(f"{newer} has its App Store tag, so {major_minor} is replaced by a newer version from main; fix forward on main "
                           f"instead of making release/{major_minor}; nothing was made")
    branch = f"release/{major_minor}"
    remote = subprocess.run(["git", "ls-remote", "origin", f"refs/heads/{branch}", f"refs/tags/{tag}"], cwd=root, capture_output=True, text=True)
    if remote.returncode != 0:
        raise ReleaseError(f"origin could not be read: {remote.stderr.strip()}; nothing was made")
    if f"refs/heads/{branch}" in remote.stdout:
        raise ReleaseError(f"{branch} already exists on origin; nothing was made")
    if f"refs/tags/{tag}" not in remote.stdout:
        raise ReleaseError(f"{tag} is not on origin, and GitHub cannot branch from a tag it lacks; push the tag first; nothing was made")
    sha = git(root, "rev-parse", f"{tag}^{{commit}}").strip()
    summary = f"{branch} at {tag} ({sha[:8]})"
    if dry_run:
        return f"Would make {summary}."
    repo = github_pages(root).removeprefix("https://github.com/")
    code, out = api(root, ["POST", f"repos/{repo}/git/refs", "--raw-field", f"ref=refs/heads/{branch}", "--raw-field", f"sha={sha}"])
    if code != 0:
        raise ReleaseError(f"GitHub did not make {branch}: {out}")
    try:
        git(root, "fetch", "origin", f"refs/heads/{branch}:refs/remotes/origin/{branch}")
    except ReleaseError as e:
        raise ReleaseError(f"GitHub made {summary}, but fetching it failed ({e}); run git fetch origin {branch}")
    return f"Made {summary}."


def cmd_status_version(root, version):
    """Every tag of `version` (its build tags, then its release tag) with the commit and subject, plus the GitHub pages that browse
    the tag and compare a build tag with the build uploaded just before it, whatever its version."""
    builds = build_tags(root)
    ordered = sorted(builds)
    mine = [(key, tag) for key, tag in sorted(builds.items()) if BUILD_TAG.match(tag)[1] == version]
    release_tag = f"v{version}" if f"v{version}" in git(root, "tag").split() else None
    if not mine and not release_tag:
        raise ReleaseError(f"no tag names {version}; nothing was uploaded as that version (tags are vX.Y.Z-bN and vX.Y.Z)")
    pages = github_pages(root)
    lines = [f"PraiseLineup {version}:"]
    for key, tag in mine:
        before = ordered.index(key) - 1
        lines += describe_tag(root, tag, pages, builds[ordered[before]] if before >= 0 else None)
    if release_tag:
        lines += describe_tag(root, release_tag, pages, None)
    lines += fix_branch_lines(root, ".".join(version.split(".")[:2]))
    return "\n".join(lines)


def describe_tag(root, tag, pages, before):
    sha, subject = git(root, "log", "-1", "--format=%h%x00%s", f"{tag}^{{commit}}").strip().split("\0", 1)
    lines = [f"  {tag}  {sha}  {subject}", f"    browse:  {pages}/tree/{tag}"]
    if before:
        lines.append(f"    compare: {pages}/compare/{before}...{tag}")
    return lines
def lower_version_tag(root, ref, version):
    """The newest tag `ref` holds of a version below `version`, build tags included: where that version's testers' builds ended."""
    found = [t for v, _, t in version_tags(root, ref) if v < version_key(version)]
    return found[-1] if found else None


def propose_version(root, ref):
    """(version, tag, counts) the commit subjects since the newest build tag `ref` holds call for, or None when there is no build
    tag or nothing since it reaches the change log; counts maps each kind that moved the number to how many commits of it. A
    breaking change or a feat raises the middle number before 1.0.0 (a breaking change the first number after it), a fix or perf
    the last. 1.0.0 is never proposed: the captain types it."""
    tags = [(v, t) for v, build, t in version_tags(root, ref) if build]
    if not tags:
        return None
    base, tag = tags[-1]
    level, counts = None, {}
    for subject in release_subjects(root, tag, ref):
        m = SUBJECT.match(subject)
        if not m:
            continue
        kind = "breaking" if m["bang"] else m["type"]
        step = {"breaking": 0 if base[0] >= 1 else 1, "feat": 1, "fix": 2, "perf": 2}.get(kind)
        if step is None:
            continue
        counts[kind] = counts.get(kind, 0) + 1
        level = step if level is None else min(level, step)
    if level is None:
        return None
    parts = list(base[:level]) + [base[level] + 1] + [0] * (2 - level)
    return ".".join(map(str, parts)), tag, counts


def counted(counts):
    """`1 feat, 2 fix` for the commits behind a proposal."""
    return ", ".join(f"{counts[kind]} {kind}" for kind in ("breaking", "feat", "fix", "perf") if kind in counts)


def check_version(root, ref, version):
    """Refuse a version a build testers have received already closed (a tag `ref` holds is at or above it, or a tag of its X.Y line at
    or above it is one `ref` does not hold), or one below what the commits since the last upload call for."""
    newest = newest_version_tag(root, ref)
    if newest and version_key(version) <= newest[0]:
        raise ReleaseError(f"{version} is not above {newest[1]}, the newest version {ref if ref == 'HEAD' else ref[:8]} holds a tag for; "
                           "a build testers have received closes its version, so a fix is the next patch version")
    clash = line_conflict(root, version, ref)
    if clash:
        raise ReleaseError(f"{version} is not above {clash}, a tag of the same line that {ref if ref == 'HEAD' else ref[:8]} does not hold "
                           "(another branch or an older commit uploaded it); a build testers have received closes its version, so a "
                           "fix takes a version above every tagged version of its line")
    proposed = propose_version(root, ref)
    if proposed and version_key(version) < version_key(proposed[0]):
        raise ReleaseError(f"{version} is below {proposed[0]}, which the commits since {proposed[1]} ({counted(proposed[2])}) call for "
                           f"(release.py bump {proposed[0]})")


def release_subjects(root, since, until="HEAD"):
    """The subjects of the commits after `since` up to `until`, newest first, leaving out those that change only how the project is
    built: a build-only scope, or the scope `tools` on a commit that changes no file of the app."""
    rng = f"{since}..{until}" if since else until
    subjects = []
    # -z keeps each path whole and unquoted; with it a commit reads "\x1e<subject>\0\n<path>\0<path>\0...".
    for record in git(root, "log", "-z", "--no-renames", "--name-only", "--format=%x1e%s", rng).split("\x1e")[1:]:
        subject, *paths = record.split("\0")
        m = SUBJECT.match(subject)
        if m and m["scope"] in BUILD_SCOPES:
            continue
        if m and m["scope"] == TOOLS_SCOPE and not any(p.lstrip("\n").startswith(APP_FOLDERS) for p in paths):
            continue
        subjects.append(subject)
    return subjects


def draft_sections(subjects):
    """Group conventional commit subjects into change log headings, keeping git's newest-first order."""
    grouped = {name: [] for _, name in SECTIONS}
    for subject in subjects:
        m = SUBJECT.match(subject)
        if not m:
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


def uploaded_build_tag(root, version):
    """The build tag of the newest upload of `version`, such as v0.2.4-b5; the change log is drafted from the commit it names."""
    found = [(build_key(m[2]), tag) for tag in git(root, "tag").split() for m in [BUILD_TAG.match(tag)] if m and m[1] == version and build_key(m[2])]
    if not found:
        raise ReleaseError(f"no build of {version} was uploaded and tagged yet; the change log is drafted after the upload")
    return max(found)[1]


def cmd_changelog(root, version, date):
    """Draft the section for `version` from the commits its uploaded build holds, since the newest tag of a lower version (an upload
    tag counts, so the draft starts where the testers' last build ended, App Store release or not): commits merged after the
    uploaded commit are not in the build and stay out."""
    if changelog_has(root, version):
        raise ReleaseError(f"{CHANGELOG} already has a section for {version}; edit it by hand")
    built = uploaded_build_tag(root, version)
    section = render_section(version, date, draft_sections(release_subjects(root, lower_version_tag(root, built, version), built)))
    path = os.path.join(root, CHANGELOG)
    text = read(path) if os.path.exists(path) else HEADER + UNRELEASED + "\n\n"
    if UNRELEASED not in text:
        raise ReleaseError(f"{CHANGELOG} has no '{UNRELEASED}' heading to put the new section under")
    write(path, text.replace(UNRELEASED + "\n", UNRELEASED + "\n\n" + section.rstrip("\n") + "\n", 1)
          .replace("\n\n\n", "\n\n"))
    return section


def check_notes(root, version, ref=None):
    """What is wrong with the What's New text of `version`: read from the working copy, or from `ref` (a branch) in git."""
    problems = []
    for lang in LANGUAGES:
        rel = f"{NOTES_DIR}/{version}/{lang}.txt"
        if ref:
            shown = subprocess.run(["git", "show", f"{ref}:{rel}"], cwd=root, capture_output=True, text=True)
            text = shown.stdout.strip() if shown.returncode == 0 else None
        else:
            path = os.path.join(root, rel)
            text = read(path).strip() if os.path.exists(path) else None
        if text is None:
            problems.append(f"{rel} is missing")
            continue
        if not text:
            problems.append(f"{rel} is empty")
        elif len(text) > NOTES_LIMIT:
            problems.append(f"{rel} is {len(text)} characters; App Store Connect takes {NOTES_LIMIT}")
    return problems


def holding_branch(root, commit, version):
    """The branch a build of `version` X.Y.Z may come from. While origin/release/X.Y exists, only it: a commit of main that is not on
    it ships a later version (X.(Y+1).0), and a commit on it uploads from it. Otherwise origin/main. A local origin/release/X.Y
    outlives the branch deleted on GitHub until `git fetch --prune origin`, so the refusal names that."""
    major_minor = ".".join(version.split(".")[:2])
    fix = f"origin/release/{major_minor}"

    def holds(ref):
        return subprocess.run(["git", "merge-base", "--is-ancestor", commit, ref], cwd=root, capture_output=True).returncode == 0

    def exists(ref):
        return subprocess.run(["git", "rev-parse", "--verify", "--quiet", ref], cwd=root, capture_output=True).returncode == 0

    on_main = exists("origin/main") and holds("origin/main")
    if exists(fix):
        if holds(fix):
            return fix
        if on_main:
            next_minor = f"{version.split('.')[0]}.{int(version.split('.')[1]) + 1}.0"
            raise ReleaseError(f"{fix} exists, so {version} ships from it, not from {commit[:8]} on main; main ships {next_minor} or "
                               f"later (release.py bump {next_minor}). If release/{major_minor} was deleted on GitHub, run git fetch "
                               "--prune origin and try again; nothing was built or uploaded")
    elif on_main:
        return "origin/main"
    raise ReleaseError(f"{commit[:8]} is on neither origin/main nor {fix} (fetch origin first); releases come from main, or from "
                       f"release/{major_minor} for a fix to a released build; nothing was built or uploaded")


def next_build(root, commit, build):
    """The build number for an upload from `commit`: one above the highest build tag on any branch and the number the commit's
    project file holds; `build` asks for a higher whole number that no tag holds."""
    own = build_key(read_version_at(root, commit)[1])
    held = build_tags(root)
    last = max([k for k in (own, max(held) if held else None) if k], default=0)  # a tag on another branch counts too
    wanted = build if build is not None else str(last + 1)
    if not re.fullmatch(r"[1-9]\d{0,3}", wanted):
        raise ReleaseError(f"{wanted!r} is not a whole build number like 7 (1 to 9999)")
    if int(wanted) in held:
        raise ReleaseError(f"build {wanted} is already held by tag {held[int(wanted)]}")
    if int(wanted) <= last:
        raise ReleaseError(f"build {wanted} does not rise above the highest build {last}")
    return wanted


def line_conflict(root, version, ref):
    """The tag of the same X.Y line, at `version` or above, that `ref` does not hold, or None. A fix on release/X.Y starts at the App
    Store build, so it does not hold the TestFlight versions main uploaded since; building one of those versions again from the
    branch would put two different builds under one version."""
    held = set(git(root, "tag", "--merged", ref).split())
    for key, _, tag in version_tags(root):
        if key[:2] == version_key(version)[:2] and key >= version_key(version) and tag not in held:
            return tag
    return None


def cmd_bump(root, version):
    """Set the version main builds toward (MARKETING_VERSION only; build numbers live in tags) in the working copy, to merge as an
    ordinary change. Without `version` it takes the proposed one, and refuses when the project file already holds that or more (a typed version may be lower). It refuses a version a tag already closed or below the proposal."""
    current, build = read_version(root)
    if version is None:
        proposed = propose_version(root, "HEAD")
        if not proposed:
            raise ReleaseError("no change since the last upload calls for a new version; type one to set it by hand")
        if version_key(current) >= version_key(proposed[0]):
            raise ReleaseError(f"{PBXPROJ} already holds {current}, at or above the proposed {proposed[0]}; type the version to lower it")
        version = proposed[0]
    if not SEMVER.match(version):
        raise ReleaseError(f"{version!r} is not a version like 1.0.0")
    if version == current:
        raise ReleaseError(f"{PBXPROJ} already holds {version}")
    check_version(root, "HEAD", version)
    write_version(root, version, build)
    return f"Version {current} -> {version} in {PBXPROJ}; the build number stays {build}."


def tag_names(version, build, release):
    return [f"v{version}-b{build}"] + ([f"v{version}"] if release else [])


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


def all_passed_commits(home, remotes=()):
    """Every commit a passing nightly full run tested, here or on one of the `remotes`, each place read once."""
    passed = set(nightly_passed_commits(home))
    for destination in remotes:
        passed.update(remote_passed_commits(destination))
    return passed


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


def newest_passed_commit(root, passed):
    """The newest commit on origin/main in `passed`, the commits a passing nightly full run tested itself, or None."""
    for commit in git(root, "rev-list", "origin/main").split():
        if commit in passed:
            return commit
    return None

def swift_sources(root, ref=None):
    """(path, text) of each Swift file of the app: from the working copy, or from `ref` (a commit or branch) in git."""
    if ref:
        listing = git(root, "ls-tree", "-r", "--name-only", ref, "--", APP_SOURCE).split("\n")
        for rel in sorted(p for p in listing if p.endswith(".swift")):
            shown = subprocess.run(["git", "show", f"{ref}:{rel}"], cwd=root, capture_output=True, text=True)
            yield rel, shown.stdout
    else:
        for folder, _, names in sorted(os.walk(os.path.join(root, APP_SOURCE))):
            for name in sorted(names):
                if name.endswith(".swift"):
                    path = os.path.join(folder, name)
                    yield os.path.relpath(path, root), read(path)


def build_switches(root, ref=None):
    """The feature switches the app's code holds, as (name, state): a remote switch is a `static let switchKey = "key"` (off until the
    owner turns it on in Owner admin; TECH-SPEC section 13) and a build-time switch is a `static let releaseEnabled = true|false`,
    named `Type.releaseEnabled`. The state is "remote" or "build-time off" or "build-time on"."""
    found = []
    for rel, text in swift_sources(root, ref):
        if "switchKey" not in text and "releaseEnabled" not in text:
            continue
        owner = None
        for line in text.split("\n"):
            typed = TYPE_LINE.match(line)
            if typed:
                owner = typed.group(1)
            hit = SWITCH_LINE.search(line)
            if hit and hit.group(2):
                found.append((hit.group(2), "remote"))
            elif hit:
                found.append((f"{owner}.releaseEnabled", f"build-time {'on' if hit.group(3) == 'true' else 'off'}"))
    return sorted(set(found))


def describe_switches(switches):
    return ", ".join(f"{name} ({state})" for name, state in switches) if switches else "none"


def review_note_sections(text):
    """The review notes by switch: each `## name` heading and the text under it."""
    sections, name = {}, None
    for line in text.split("\n"):
        head = re.match(r"^##\s+(.+?)\s*$", line)
        if head:
            name = head.group(1).strip("`")
            sections[name] = []
        elif name is not None:
            sections[name].append(line)
    return {k: "\n".join(v).strip() for k, v in sections.items()}


def check_review_notes(root, switches, ref=None):
    """What is wrong with the App Review notes: each switch needs its own `## name` section with text in docs/app-store/review-notes.md
    (App Store guideline 2.3.1 asks for new features to be described with specificity). Read from the working copy, or from `ref`."""
    if not switches:
        return []
    if ref:
        shown = subprocess.run(["git", "show", f"{ref}:{REVIEW_NOTES}"], cwd=root, capture_output=True, text=True)
        text = shown.stdout if shown.returncode == 0 else None
    else:
        path = os.path.join(root, REVIEW_NOTES)
        text = read(path) if os.path.exists(path) else None
    if text is None:
        return [f"{REVIEW_NOTES} is missing, and the build holds switches: {describe_switches(switches)}"]
    sections = review_note_sections(text)
    return [f"{REVIEW_NOTES} has no text for the switch {name} ({state}): add a `## {name}` section saying what App Review sees"
            for name, state in switches if not sections.get(name)]


def clone_at(root, commit, into):
    """A clean clone of `commit` in `into`, sharing the working copy's objects: nothing of the working copy's own files, branch or
    uncommitted edits comes with it."""
    git(root, "clone", "-q", "--shared", "--no-checkout", root, into)
    git(into, "checkout", "-q", "--detach", commit)
    if git(into, "status", "--porcelain").strip():
        raise ReleaseError("the clone is not clean after checkout; nothing was built or uploaded")


def cmd_upload(root, commit, version, release, confirm, runner=run, archives=ARCHIVES, nightly_home=NIGHTLY_HOME, override=None,
               confirm_override=None, nightly_remotes=NIGHTLY_REMOTES, build=None, login=None, confirm_text=None, dry_run=False):
    """Archive a clean clone of `commit` into Xcode's Archives folder, upload, and only after "Upload succeeded" tag `commit` and push.
    `commit` defaults to the newest passed commit on origin/main. The version is the one the commit's project file holds; `version`,
    when given, must match it. `confirm` is asked once, before anything is built. With the release login (`login`, release_login.py:
    its two values and the Infisical project of the App Store Connect key), `confirm_text` replaces the typed yes and must be exactly
    "<version> (<build>) <commit>", which `dry_run` prints after every check and builds nothing."""
    if confirm_text is not None and not login:
        raise ReleaseError("--confirm belongs to the release login, which is not set; a hand run asks for the typed yes; "
                           "nothing was built or uploaded")
    if login and confirm_text is None and not dry_run:
        raise ReleaseError("the release login needs --confirm \"<version> (<build>) <commit>\" (upload --dry-run prints it); "
                           "nothing was built or uploaded")
    passed = all_passed_commits(nightly_home, nightly_remotes)
    if commit is None:
        commit = newest_passed_commit(root, passed)
        if commit is None:
            raise ReleaseError("no commit on origin/main has a passing nightly full run (fetch origin first); nothing was built or uploaded")
    elif subprocess.run(["git", "cat-file", "-e", f"{commit}^{{commit}}"], cwd=root, capture_output=True).returncode != 0:
        raise ReleaseError(f"{commit} is not a commit of this repository (fetch origin first); nothing was built or uploaded")
    commit = git(root, "rev-parse", f"{commit}^{{commit}}").strip()
    held_version = read_version_at(root, commit)[0]
    if not SEMVER.match(held_version):
        raise ReleaseError(f"{commit[:8]} holds the version {held_version!r}, which is not like 1.0.0; nothing was built or uploaded")
    if version is not None and version != held_version:
        raise ReleaseError(f"{commit[:8]} builds toward {held_version}, not {version}; bump the version through the gate first "
                           "(release.py bump); nothing was built or uploaded")
    version = held_version
    branch = holding_branch(root, commit, version)
    if branch.startswith("origin/release/"):
        # A fix's version must clear tags main pushed from another clone, so read origin's tags, not only this clone's.
        try:
            git(root, "fetch", "--quiet", "--tags", "origin")
        except ReleaseError as e:
            raise ReleaseError(f"origin's tags could not be fetched ({e}); nothing was built or uploaded")
    try:
        check_version(root, commit, version)
    except ReleaseError as e:
        raise ReleaseError(f"{e}; nothing was built or uploaded")
    build = next_build(root, commit, build)
    expected = f"{version} ({build}) {commit}" + (f" override: {override}" if override else "")
    tags = tag_names(version, build, release)
    existing = [t for t in tags if t in git(root, "tag").split()]
    if existing:
        raise ReleaseError(f"tag {existing[0]} already exists; nothing was built or uploaded")
    problems = check_notes(root, version, ref=branch)
    if problems:
        raise ReleaseError(f"{version} is not ready: its What's New text merges ahead of the release, with the work, and is read from "
                           f"{branch}:\n- " + "\n- ".join(problems) + "\nNothing was built or uploaded.")
    switches = build_switches(root, commit)
    problems = check_review_notes(root, switches, ref=branch)
    if problems:
        raise ReleaseError(f"{version} is not ready: App Review needs a description of every feature switch, merged ahead of the release "
                           f"and read from {branch}:\n- " + "\n- ".join(problems) + "\nNothing was built or uploaded.")
    subject = git(root, "log", "-1", "--format=%s", commit).strip()
    label = f"{commit[:8]} {subject}"
    tag_message = f"PraiseLineup {version} ({build}), uploaded; switches: {describe_switches(switches)}"
    if commit in passed:
        tag_message += f"; nightly full run passed on {commit[:8]}"
    else:
        if not override:
            remotes_hint = f"; also read over ssh from {', '.join(nightly_remotes)}" if nightly_remotes else ""
            raise ReleaseError(f"no passing nightly full run covers {commit[:8]} itself: nothing was built or uploaded. Build the commit "
                               f"the nightly run passed (read its result in {nightly_home}/latest/summary.md{remotes_hint}), or ask the captain "
                               "to allow it and run upload --override \"reason\".")
        # A login run has no terminal: its --confirm text names the override, and that is the captain's tap on it.
        if not dry_run and not login and (confirm_override is None or not confirm_override(commit[:8], override)):
            raise ReleaseError("the override was not confirmed; nothing was built or uploaded")
        tag_message += f"; override by the captain, no passing nightly full run on {commit[:8]}: {override}"
    print(f"This build holds these feature switches (technical release, new features ship off): {describe_switches(switches)}")
    if dry_run:
        print(f"Dry run: everything checked; nothing was built, uploaded or tagged. To upload, run upload --confirm \"{expected}\"")
        return []
    if login and confirm_text != expected:
        raise ReleaseError(f"--confirm does not match {expected!r}; nothing was built or uploaded")
    release_login.remove_stale_keys()
    work = tempfile.mkdtemp(prefix=release_login.upload_folder_prefix())
    try:
        clone = os.path.join(work, "clone")
        clone_at(root, commit, clone)
        write_version(clone, version, build)
        env = release_login.session_env(login[0]) if login else None
        write_ids(clone, env)
        if not login and not confirm(version, build, label):
            raise ReleaseError("not confirmed; nothing was built or uploaded")
        key = release_login.key_options(release_login.write_asc_key(env, login[1], os.path.join(work, "asc"))) if login else []
        day = os.path.join(archives, datetime.date.today().isoformat())
        os.makedirs(day, exist_ok=True)
        archive = os.path.join(day, f"PraiseLineup {version} ({build}).xcarchive")
        export = os.path.join(work, "export")
        code, _ = runner(["xcodebuild", "archive", "-project", PROJECT, "-scheme", ARCHIVE_SCHEME,
                          "-destination", "generic/platform=iOS", "-archivePath", archive,
                          "-derivedDataPath", os.path.join(work, "derived"), "-allowProvisioningUpdates", *key], clone)
        if code != 0:
            raise ReleaseError(f"the archive failed (exit {code}); nothing was uploaded and nothing was tagged")
        empty = empty_ids(archive)
        if empty:
            shutil.rmtree(archive, ignore_errors=True)
            keys, features = [k for k, _ in empty], [f for _, f in empty]
            raise ReleaseError(f"the archived app's {listed(keys, 'and')} {'is' if len(keys) == 1 else 'are'} empty, so it would ship without "
                               f"{listed(features, 'or')}; nothing was uploaded and nothing was tagged, and the archive was removed. "
                               "Check the clone's ios/Config/*.local.xcconfig and the app's Info.plist keys, then run upload again.")
        code, out = runner(["xcodebuild", "-exportArchive", "-archivePath", archive, "-exportOptionsPlist", EXPORT_OPTIONS,
                            "-exportPath", export, "-allowProvisioningUpdates", *key], clone)
        if code != 0 or "Upload succeeded" not in out:
            raise ReleaseError(f"the upload did not report 'Upload succeeded' (exit {code}); nothing was tagged. "
                               "Check App Store Connect before trying again: the build may have arrived.")
    finally:
        shutil.rmtree(work, ignore_errors=True)
    for tag in tags:
        git(root, "tag", "-a", tag, commit, "-m", tag_message)
    done, err = push_tags(root, tags)
    if not done:
        raise ReleaseError(f"uploaded and tagged {', '.join(tags)}, but the push failed: {err}\n"
                           f"Push them with: git push origin " + " ".join(f"refs/tags/{t}" for t in tags))
    return tags


def push_tags(root, tags):
    done = subprocess.run(["git", "push", "origin", *[f"refs/tags/{t}" for t in tags]], cwd=root,
                          capture_output=True, text=True)
    return done.returncode == 0, done.stderr.strip()


def ask_yes(version, build, commit):
    try:
        answer = input(f"Upload PraiseLineup {version} ({build}) to App Store Connect from a clean clone of {commit}? Type yes: ")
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
    st = sub.add_parser("status")
    st.add_argument("version", nargs="?", help="list this version's tags, commits and GitHub pages instead")
    fb = sub.add_parser("fix-branch")
    fb.add_argument("major_minor", metavar="X.Y")
    fb.add_argument("--dry-run", action="store_true", help="say what would be made and make nothing")
    b = sub.add_parser("bump")
    b.add_argument("version", nargs="?")
    c = sub.add_parser("changelog")
    c.add_argument("version")
    n = sub.add_parser("notes-check")
    n.add_argument("version", nargs="?")
    u = sub.add_parser("upload")
    u.add_argument("--commit", help="the commit the nightly full run passed (default: the newest passed commit on origin/main)")
    u.add_argument("--version", help="optional; must be the version the commit's project file holds")
    u.add_argument("--build", metavar="N", help="a whole build number above every build tag (default: the next one)")
    u.add_argument("--release", action="store_true")
    u.add_argument("--override", metavar="REASON")
    u.add_argument("--dry-run", action="store_true", help="run every check, print the --confirm text and build nothing")
    u.add_argument("--confirm", metavar="TEXT", help='"<version> (<build>) <commit>" exactly, as --dry-run prints it; replaces the typed yes')
    args = p.parse_args(argv)
    root = root_of(os.getcwd())
    try:
        if args.cmd == "status" and args.version:
            print(cmd_status_version(root, args.version))
        elif args.cmd == "fix-branch":
            print(cmd_fix_branch(root, args.major_minor, dry_run=args.dry_run))
        elif args.cmd == "status":
            version, build = read_version(root)
            held = build_tags(root)
            for line in fix_branch_lines(root):
                print(line)
            print(f"PraiseLineup {version} is the version checked in, with {build} as its build-number floor; last release tag: "
                  f"{last_release_tag(root) or 'none'}; last build tag: {held[max(held)] if held else 'none'}; "
                  f"next build number: {next_build(root, 'HEAD', None)}")
            proposed = propose_version(root, "HEAD")
            if proposed:
                print(f"Proposed version: {proposed[0]}, from {counted(proposed[2])} since {proposed[1]}.")
                if version_key(version) < version_key(proposed[0]):
                    print(f"The checked-in version is below it, so upload would refuse it: release.py bump {proposed[0]}")
            else:
                print("Proposed version: none; nothing since the last upload reaches the change log (type a version to bump by hand).")
        elif args.cmd == "bump":
            print(cmd_bump(root, args.version))
            print("Merge it through the gate like any change; the next upload builds that version.")
        elif args.cmd == "changelog":
            print(cmd_changelog(root, args.version, datetime.date.today().isoformat()), end="")
            print(f"Drafted into {CHANGELOG}. Edit it, then merge it through the gate.")
        elif args.cmd == "notes-check":
            version = args.version or read_version(root)[0]
            problems = check_notes(root, version) + check_review_notes(root, build_switches(root))
            if problems:
                raise ReleaseError("\n".join(problems))
            print(f"What's New for {version} is ready in {', '.join(LANGUAGES)}; review notes cover: {describe_switches(build_switches(root))}.")
        elif args.cmd == "upload":
            login = release_login.login_from_environ(os.environ)
            # A stopped run (SIGTERM, SIGHUP) must still reach cmd_upload's finally, which removes the App Store Connect key.
            for stopping in (signal.SIGTERM, signal.SIGHUP):
                signal.signal(stopping, lambda number, frame: sys.exit(1))
            for key in (*release_login.LOGIN_KEYS, release_login.ASC_PROJECT_VAR):
                os.environ.pop(key, None)  # no program the upload starts needs them
            tags = cmd_upload(root, args.commit, args.version, args.release, ask_yes, override=args.override,
                              confirm_override=ask_override, build=args.build, login=login if login[0] else None,
                              confirm_text=args.confirm, dry_run=args.dry_run)
            if tags:
                print("Uploaded, tagged and pushed " + ", ".join(tags) + ".")
    except ReleaseError as e:
        print(e, file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
