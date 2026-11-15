#!/usr/bin/env python3
"""Version, build number, change log, What's New text and release tags for the app (PLS-311 plan A, task 2).

The version lives in one place: MARKETING_VERSION and CURRENT_PROJECT_VERSION in ios/PraiseLineup.xcodeproj/project.pbxproj
(both targets inherit them). Every release step goes through this script, so a build number is never typed by hand.

  release.py status                    print the version, the build number and the last release tag
  release.py bump 1.0.0 [--build U.A]  set the version; the build number defaults to the next upload, written U.1
  release.py changelog [VERSION]       draft CHANGELOG.md's next section from the commit subjects since the last release tag
  release.py notes-check [VERSION]     check docs/release-notes/<VERSION>/en.txt and nl.txt exist and fit App Store Connect
  release.py tag [--release]           check everything, then tag this commit v<VERSION>-b<BUILD>; --release also tags v<VERSION>

A build number is <upload>.<attempt>, like Infinitary's TestFlight builds (0.15.0 (21.1)): the upload counts every build
made for TestFlight, from 1 at the reset to 0.2.0, and keeps counting across versions (0.2.0 (1.1), 0.2.0 (2.1), 0.3.0 (3.1)).
The attempt is always 1. Upload 1 to 9999 and attempt 1 to 99 are the limits App Store Connect takes for CFBundleVersion.
Builds 1 and 352 stay under 0.1.0, as whole numbers. The upload options in ios/ExportOptions.plist tell Xcode not to change them.

Nothing here pushes: tag pushes are the captain's step, and `tag` prints the command.
Run the tests with: python3 ios/Tools/test_release.py
"""

import argparse
import datetime
import os
import re
import subprocess
import sys

PBXPROJ = "ios/PraiseLineup.xcodeproj/project.pbxproj"
CHANGELOG = "CHANGELOG.md"
NOTES_DIR = "docs/release-notes"
LANGUAGES = ("en", "nl")
NOTES_LIMIT = 4000  # App Store Connect's What's New and TestFlight's What to Test both stop at 4,000 characters.
RELEASE_TAG = re.compile(r"^v(\d+)\.(\d+)\.(\d+)$")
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


def write_version(root, version, build):
    path = os.path.join(root, PBXPROJ)
    text = read(path)
    text = re.sub(r"(MARKETING_VERSION = )[^;]+;", rf"\g<1>{version};", text)
    text = re.sub(r"(CURRENT_PROJECT_VERSION = )[^;]+;", rf"\g<1>{build};", text)
    write(path, text)


def last_release_tag(root):
    tags = []
    for tag in git(root, "tag", "--merged", "HEAD").split():
        m = RELEASE_TAG.match(tag)
        if m:
            tags.append((tuple(int(g) for g in m.groups()), tag))
    return max(tags)[1] if tags else None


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


def cmd_bump(root, version, build):
    if not SEMVER.match(version):
        raise ReleaseError(f"{version!r} is not a version like 1.0.0")
    current_version, current = read_version(root)
    if version_key(version) < version_key(current_version):
        raise ReleaseError(f"{version} is below the current version {current_version}")
    last = build_key(current)
    if last is None and version == current_version:
        raise ReleaseError(f"{version} holds the whole-number build {current}; the dotted builds start under a new version")
    wanted = build if build is not None else f"{last[0] + 1 if last else 1}.1"
    if build_key(wanted) is None or build_key(wanted)[1] != 1:
        raise ReleaseError(f"{wanted!r} is not a build number like 3.1 (upload 1 to 9999, then .1)")
    if last and build_key(wanted) <= last:
        raise ReleaseError(f"build {wanted} does not rise above the current build {current}")
    write_version(root, version, wanted)
    return version, wanted


def cmd_tag(root, release):
    version, build = read_version(root)
    problems = check_notes(root, version)
    if not changelog_has(root, version):
        problems.append(f"{CHANGELOG} has no section for {version}")
    if git(root, "status", "--porcelain").strip():
        problems.append("the working copy has uncommitted changes; commit them first so the tag names the build")
    if problems:
        raise ReleaseError("not ready to tag:\n- " + "\n- ".join(problems))
    tags = [f"v{version}-b{build}"] + ([f"v{version}"] if release else [])
    existing = [t for t in tags if t in git(root, "tag").split()]
    if existing:
        raise ReleaseError(f"tag {existing[0]} already exists; bump the build number first")
    for tag in tags:
        git(root, "tag", "-a", tag, "-m", f"PraiseLineup {version} ({build})")
    return tags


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
            print("Tagged " + ", ".join(tags) + ". Push them with: git push <remote> " + " ".join(tags))
    except ReleaseError as e:
        print(e, file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
