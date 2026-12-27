#!/usr/bin/env python3
"""Presentation check run by hand (docs/CI-CD.md): every sheet, full-screen cover and page opened by a flag goes through the design system.

Why it exists: an iPad app running on a Mac draws a sheet's or full-screen cover's content without the objects its presenter has in
the environment, and the first panel that reads one stops the app (PLS-922: Add a song of your own, Build a setlist and stage mode).
`plSheet` and `plFullScreenCover` in ios/PraiseLineup/DesignSystem/Components/Navigation.swift give the objects again
(`PLPresentationCarry`); a plain `.sheet(`, `.fullScreenCover(`, `.popover(` or `.inspector(` elsewhere would open a panel without
them, which no simulator shows.

A page pushed with SwiftUI's own `.navigationDestination(isPresented:` can redraw itself and the page under it without a pause until SwiftUI
has worked out how to compare them, which a busy device does late (issue #1434); `plPush` in the same file does not. A date, a song and a
new date's setlist, opened by an `item:` or a stack's path (`for:`), were measured the same way and did not.

This lists each such line in the Swift files git tracks and fails when there is one.

  check_presentations.py     check the working copy's tracked Swift files
Stdlib only, so it needs nothing installed.
"""

import os
import re
import subprocess
import sys

ROOT = subprocess.run(["git", "rev-parse", "--show-toplevel"], capture_output=True, text=True, check=True,
                      cwd=os.path.dirname(os.path.abspath(__file__))).stdout.strip()
# The one file that uses SwiftUI's own modifiers, inside the helpers.
HELPERS = "ios/PraiseLineup/DesignSystem/Components/Navigation.swift"
# What a line may not hold, and what to use in its place.
RULES = [
    (re.compile(r"\.(sheet|fullScreenCover|popover|inspector)\s*\("),
     "open it with plSheet or plFullScreenCover, which give the panel the app's objects on a Mac (PLS-922)"),
    (re.compile(r"\.navigationDestination\s*\(\s*isPresented\s*:"),
     "push it with plPush, which hands SwiftUI the same value on every redraw (issue #1434)"),
]


def findings(paths, read):
    bad = []
    for path in paths:
        if path == HELPERS:
            continue
        for n, line in enumerate(read(path).splitlines(), 1):
            code = line.split("//", 1)[0]
            bad += [f"{path}:{n}: {line.strip()[:100]}\n  {instead}" for raw, instead in RULES if raw.search(code)]
    return bad


def main():
    out = subprocess.run(["git", "ls-files", "-z", "--", "*.swift"], capture_output=True, check=True, cwd=ROOT).stdout
    paths = [p for p in out.decode().split("\0") if p]

    def read(path):
        with open(os.path.join(ROOT, path), encoding="utf-8") as fh:
            return fh.read()

    bad = findings(paths, read)
    for line in bad:
        print(line)
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main())
