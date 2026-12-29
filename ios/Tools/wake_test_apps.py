#!/usr/bin/env python3
"""Keeps the hidden apps of one working copy's no-simulator test run at normal priority: wake_test_apps.py <working copy>

simless turns App Nap off as each hidden app starts, but on a busy Mac macOS can put one in the background band before that takes
hold. It then stays there, gets almost no processor time, and the run fails with "timed out waiting for response".
no_simulator_tests.sh runs this beside the tests and stops it with them. Apps of other working copies are left alone.
"""

import json
import os
import subprocess
import sys
import time

CACHE = os.path.expanduser("~/Library/Caches/simless")
BACKGROUND = 4  # the priority macOS gives a process in the background band


def slot_folders(worktree):
    try:
        with open(os.path.join(CACHE, "state.json")) as file:
            slots = json.load(file)["slots"]
    except (OSError, ValueError, KeyError):
        return ()  # simless has not written it yet, or is writing it now: the next look reads it
    return tuple(
        os.path.join(CACHE, "slots", f"{slot['bundleBase']}.simless{slot['n']}" + (f"-{slot['kind']}" if slot.get("kind") else "")) + "/"
        for slot in slots if slot.get("worktree") == worktree)


def wake(worktree):
    folders = slot_folders(worktree)
    if not folders:
        return
    listed = subprocess.run(["ps", "-Awwo", "pid=,pri=,comm="], capture_output=True, text=True).stdout
    for line in listed.splitlines():
        pid, priority, program = line.split(None, 2)
        if int(priority) <= BACKGROUND and program.startswith(folders):
            subprocess.run(["taskpolicy", "-B", "-p", pid], stderr=subprocess.DEVNULL)


if __name__ == "__main__":
    started_by = os.getppid()
    while os.getppid() == started_by:
        wake(sys.argv[1])
        time.sleep(2)
