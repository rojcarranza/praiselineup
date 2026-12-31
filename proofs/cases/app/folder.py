#!/usr/bin/env python3
"""Gives the proof check that runs now a kept build folder of its own: folder.py <first folder> <note> <pid>.

Prints whom the folder is for and the folder, or nothing when the check has to build in its own checkout. <pid> is the build.sh
that asks. The folders are the first one, <first>-2 and <first>-3. docs/state-machines/ProofBuilds.tla has the rules that the steps here keep.

The file `owner` in a folder names the process the folder is for, by its id and the moment it started, since ids are used again.
That process is the scripts/proofs.sh the caller runs under, so every script of a check gets the same folder until the check
ends, also when it is killed. A script run by hand is on its own. <note> is a file in the checkout: it names the check that
found every folder in use, so its later scripts build in the checkout too.
"""

import ctypes
import errno
import fcntl
import os
import struct
import sys

import mirror

# About 1.3 GB each.
MOST = 3
SHELLS = {"sh", "bash", "dash", "zsh", "ksh"}

libc = ctypes.CDLL(None, use_errno=True)


def process(pid):
    """(parent, when it started) of a process, None when it has ended. Raises PermissionError for another person's and where a sandbox hides it."""
    # struct proc_bsdinfo in <sys/proc_info.h>. ps is no help: it is refused in a sandbox.
    info = ctypes.create_string_buffer(136)
    flavor = 3
    if libc.proc_pidinfo(pid, flavor, ctypes.c_uint64(0), info, len(info)) == len(info):
        return struct.unpack_from("I", info, 16)[0], "{}.{:06}".format(*struct.unpack_from("QQ", info, 120))
    code = ctypes.get_errno()
    if code == errno.ESRCH:
        return None
    raise PermissionError(code, f"process {pid} cannot be read")


def another_persons(pid):
    """Whether a process is known to be another person's. macOS answers this much about any process, but a sandbox may not."""
    # struct proc_bsdshortinfo in <sys/proc_info.h>.
    info = ctypes.create_string_buffer(64)
    flavor = 13
    if libc.proc_pidinfo(pid, flavor, ctypes.c_uint64(0), info, len(info)) != len(info):
        return False
    return struct.unpack_from("I", info, 36)[0] != os.getuid()


def arguments(pid):
    """The words a process of this person was started with."""
    query = (ctypes.c_int * 3)(1, 49, pid)  # CTL_KERN, KERN_PROCARGS2
    words = ctypes.create_string_buffer(1 << 20)
    size = ctypes.c_size_t(len(words))
    if libc.sysctl(query, 3, words, ctypes.byref(size), None, 0):
        raise PermissionError(ctypes.get_errno(), f"the words of process {pid} cannot be read")
    count = struct.unpack_from("i", words)[0]
    # The program's path, zeros up to a boundary, then the words.
    rest = words.raw[4:size.value].partition(b"\0")[2].lstrip(b"\0")
    return [os.fsdecode(word) for word in rest.split(b"\0")[:count]]


def runs_the_check(words):
    if not words or os.path.basename(words[0]).lstrip("-") not in SHELLS:
        return False
    for word in words[1:]:
        if not word.startswith("-"):
            return os.path.basename(word) == "proofs.sh"
        # What follows is then a command, which can end in the script's name too.
        if "c" in word and not word.startswith("--"):
            return False
    return False


def check_of(pid):
    """The process whose end is the end of the check that <pid> belongs to, as (id, when it started)."""
    found, words, at = None, None, pid
    while at > 1:
        try:
            facts = process(at)
            here = arguments(at) if facts else None
        except PermissionError:
            if at == pid:
                raise
            break  # A parent outside the sandbox the check runs in.
        if not facts:
            break
        # The shell forks itself for each part of a check, so the check is the outermost of the same command.
        if found and here != words:
            break
        if runs_the_check(here):
            found, words = (at, facts[1]), here
        at = facts[0]
    return found or (pid, process(pid)[1])


def read(path):
    try:
        with open(path, encoding="utf-8") as file:
            return file.read().strip()
    except FileNotFoundError:
        return ""


def write(path, text):
    # Whole or not at all, so a claim that is stopped leaves no half a name.
    with open(f"{path}.new", "w", encoding="utf-8") as file:
        file.write(text + "\n")
    os.replace(f"{path}.new", path)


def ended(owner):
    if not owner:
        return True
    pid, _, started = owner.partition(" ")
    try:
        facts = process(int(pid))
    except PermissionError:
        # The check was this person's, so its id has gone to another program.
        return another_persons(int(pid))
    return facts is None or facts[1] != started


def claim(first, note, checkout, pid):
    # Held to the end of this program, so two claims never look at the same time.
    turn = os.open(os.path.join(first, "claims"), os.O_CREAT | os.O_RDWR, 0o644)
    fcntl.flock(turn, fcntl.LOCK_EX)
    me = "{} {}".format(*check_of(pid))
    folders = [first] + [f"{first}-{number}" for number in range(2, MOST + 1)]
    kept = [folder for folder in folders if os.path.isdir(folder)]
    for folder in kept:
        if read(os.path.join(folder, "owner")) == me:
            return me, folder
    if read(note) == me:
        return None

    free = []
    for folder in kept:
        if not ended(read(os.path.join(folder, "owner"))):
            continue
        # A program that outlived its check can still build there. This lock is build.sh's, and stays held until the owner is written.
        lock = os.open(os.path.join(folder, "lock"), os.O_CREAT | os.O_RDWR, 0o644)
        try:
            fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
        except BlockingIOError:
            continue
        free.append(folder)
    if free:
        # The one with the least to build again, which for the next push of a branch is the one it used before.
        folder = min(free, key=lambda one: mirror.differences(checkout, os.path.join(one, "src")))
    else:
        folder = next((one for one in folders if one not in kept), None)
        if folder is None:
            os.makedirs(os.path.dirname(note), exist_ok=True)
            write(note, me)
            return None
        os.mkdir(folder)
    write(os.path.join(folder, "owner"), me)
    return me, folder


if __name__ == "__main__":
    app = os.path.dirname(os.path.abspath(__file__))
    try:
        given = claim(sys.argv[1], sys.argv[2], os.path.join(app, "../../.."), int(sys.argv[3]))
    except OSError as error:
        sys.exit(f"proof build: no kept folder can be had: {error}")
    if given:
        print(*given)
