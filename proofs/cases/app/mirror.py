#!/usr/bin/env python3
"""Makes a kept folder hold exactly the files the proof build reads, by content: mirror.py <checkout> <copy> <stamp>.

A file whose bytes did not change is left alone, so Swift sees its old time and does not rebuild it. Links are followed,
so the copy holds the app's own files. Anything it cannot copy, a link to nothing included, is an error: build.sh then
builds in the checkout itself. rsync is not used, because macOS's (openrsync) fails on these links and on a folder that
became a file. The stamp file says a build was made of what the copy holds, so it is removed before the copy changes.
"""

import filecmp
import os
import shutil
import sys

# What Package.swift builds: its own package and the app's local ones.
PARTS = ("ios/Packages", "proofs/cases/app")
# What a by-hand `swift build` or `swift test` leaves inside a package.
LEFT_OUT = {".build", ".swiftpm", "__pycache__"}


def fail(error):
    raise error


def sources(checkout):
    """Each file to copy, by its path in the checkout."""
    found = {}
    for part in PARTS:
        for folder, folders, files in os.walk(os.path.join(checkout, part), onerror=fail, followlinks=True):
            folders[:] = [name for name in folders if name not in LEFT_OUT]
            for name in files:
                path = os.path.join(folder, name)
                found[os.path.relpath(path, checkout)] = path
    return found


def same(source, target):
    return os.path.isfile(target) and filecmp.cmp(source, target, shallow=False)


def differences(checkout, copy):
    """How many files the copy lacks, has too many or holds with other bytes."""
    wanted = sources(checkout)
    held = {os.path.relpath(os.path.join(folder, name), copy) for folder, _, files in os.walk(copy) for name in files}
    return len(held - wanted.keys()) + sum(not same(source, os.path.join(copy, relative)) for relative, source in wanted.items())


def mirror(checkout, copy, stamp):
    def changing():
        # Before the change itself, so a mirror cut short never leaves the stamp beside other files.
        if os.path.exists(stamp):
            os.remove(stamp)

    wanted = sources(checkout)
    os.makedirs(copy, exist_ok=True)
    # Removal comes first: a file that became a folder, or a name that changed only its case, must be gone before the copy.
    for folder, folders, files in os.walk(copy, topdown=False, onerror=fail):
        for name in files + folders:
            path = os.path.join(folder, name)
            if os.path.islink(path):
                changing()
                os.remove(path)
            elif os.path.isdir(path):
                if not os.listdir(path):
                    changing()
                    os.rmdir(path)
            elif os.path.relpath(path, copy) not in wanted:
                changing()
                os.remove(path)
    for relative, source in wanted.items():
        target = os.path.join(copy, relative)
        os.makedirs(os.path.dirname(target), exist_ok=True)
        if not same(source, target):
            changing()
            shutil.copyfile(source, target)


if __name__ == "__main__":
    mirror(sys.argv[1], sys.argv[2], sys.argv[3])
