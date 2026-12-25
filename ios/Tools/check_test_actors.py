#!/usr/bin/env python3
"""Check run by hand (docs/CI-CD.md): a unit test file that uses XCTest must have a main-actor test (TECH-SPEC section 16).

Why it exists: Swift Testing starts tests together, and each test's time limit runs while the test waits for the main actor, so a
test of main-actor code can time out with no fault of its own. Code that needs no main actor is written in Swift Testing, with
@Test(arguments:) where cases repeat. XCTest runs one test at a time, so main-actor code stays in XCTest or in a `.serialized`
Swift Testing suite. A file that uses XCTest and holds no main-actor test has no reason to: it fails here, unless
ios/Tools/known_findings.tsv lists it (the files written before the rule).

A file passes when it names no XCTest class, or when it marks code `@MainActor`, or when it extends a test class the folder's
other files mark `@MainActor` (SyncTestCase). Folders under PraiseLineupTests are all read, and so is each local package's Tests folder
(ios/Packages/<package>/Tests), whose tests `swift test` runs on the Mac.

  check_test_actors.py     check the working copy's Swift files in ios/PraiseLineupTests and ios/Packages/*/Tests
Stdlib only, so it needs nothing installed.
"""

import os
import re
import subprocess
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from known_findings import new_findings  # noqa: E402

ROOT = subprocess.run(["git", "rev-parse", "--show-toplevel"], capture_output=True, text=True, check=True,
                      cwd=os.path.dirname(os.path.abspath(__file__))).stdout.strip()
FOLDER = "ios/PraiseLineupTests/"
PACKAGES = "ios/Packages/"
CLASS = re.compile(r"\bclass\s+(\w+)\s*:\s*([^{]*)")
MAIN_ACTOR_CLASS = re.compile(r"@MainActor\s+(?:(?:open|public|internal|final)\s+)*class\s+(\w+)")
MAIN_ACTOR = re.compile(r"@MainActor\b")


def parents_of(text):
    """Each class declared in the text with its parent names."""
    return {m.group(1): {p.strip() for p in m.group(2).split(",")} for m in CLASS.finditer(text)}


def xctest_classes(texts):
    """Names of classes that reach XCTestCase through the folder's own classes, such as a test case base."""
    declared = {}
    for text in texts:
        declared.update(parents_of(text))
    found, grew = set(), True
    while grew:
        grew = False
        for name, parents in declared.items():
            if name not in found and ("XCTestCase" in parents or parents & found):
                found.add(name)
                grew = True
    return found


def main_actor_classes(texts):
    return {m.group(1) for text in texts for m in MAIN_ACTOR_CLASS.finditer(text)}


def findings(files):
    """files maps a path to its text; one finding per XCTest file with no main-actor test."""
    texts = list(files.values())
    xctest, on_main = xctest_classes(texts), main_actor_classes(texts)
    bad = []
    for path, text in sorted(files.items()):
        mine = parents_of(text)
        if not any(name in xctest for name in mine) or MAIN_ACTOR.search(text):
            continue
        # A class that extends a main-actor base runs on the main actor.
        if any(parents & on_main for parents in mine.values()):
            continue
        bad.append(f"{path}:1: XCTest file with no main-actor test; write it in Swift Testing, or mark its main-actor tests @MainActor (TECH-SPEC section 16)")
    return bad


def test_folders(root):
    """The app's unit test folder and each local package's Tests folder."""
    packages = os.path.join(root, PACKAGES)
    names = sorted(os.listdir(packages)) if os.path.isdir(packages) else []
    return [os.path.join(root, FOLDER)] + [os.path.join(packages, name, "Tests") for name in names]


def read_folder(root):
    """Every Swift file under the unit test folders of a working copy, by path from its top."""
    files = {}
    for top in test_folders(root):
        for folder, _, names in os.walk(top):
            for name in names:
                if name.endswith(".swift"):
                    with open(os.path.join(folder, name), encoding="utf-8") as fh:
                        files[os.path.relpath(os.path.join(folder, name), root).replace(os.sep, "/")] = fh.read()
    return files


def main(root=ROOT):
    bad = new_findings(root, "test-actors", findings(read_folder(root)))
    print("\n".join(bad))
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main())
