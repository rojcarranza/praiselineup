"""Ends a command and everything it started: end_session(process), for a process started with start_new_session=True. A script calls it in a
`finally`, and exit_when_stopped() first, so that a signal to the script gets there too.

Swift gives each test program and each compiler a process group of its own, so killing the command's group leaves them running. They stay in
the command's session, also once it has gone.
"""

import ctypes
import os
import signal
import sys
import time

LIMIT = 10.0
STOPS = (signal.SIGTERM, signal.SIGHUP)


def exit_when_stopped():
    """Has SIGTERM and SIGHUP raise SystemExit, as Ctrl-C raises KeyboardInterrupt. Only the first: the next must not cut a `finally` short."""
    def stop(number, _):
        for each in (signal.SIGINT, *STOPS):
            signal.signal(each, signal.SIG_IGN)
        sys.exit(128 + number)

    for number in STOPS:
        if signal.getsignal(number) == signal.SIG_DFL:  # not under nohup, which has a run go on when its terminal closes
            signal.signal(number, stop)


def processes():
    """Every process id on the Mac. Asked of the system, because macOS starts no `ps` inside a sandbox."""
    system = ctypes.CDLL(None)
    # Room for the processes that start between the two calls.
    ids = (ctypes.c_int * (system.proc_listallpids(None, 0) + 500))()
    return ids[:system.proc_listallpids(ids, ctypes.sizeof(ids))]


def members(session):
    """The processes of the session that still run; one that has ended has no session, also before its parent collects it."""
    found = []
    for pid in processes():
        try:
            if os.getsid(pid) == session:
                found.append(pid)
        except OSError:
            pass
    return found


def end_session(process):
    """Kills the command first, so that it starts nothing more, and then its session until none of it is left. A signal waits for that."""
    before = signal.pthread_sigmask(signal.SIG_BLOCK, (signal.SIGINT, *STOPS))
    try:
        kill_all(process)
    finally:
        signal.pthread_sigmask(signal.SIG_SETMASK, before)


def kill_all(process):
    process.kill()
    process.wait()
    deadline = time.monotonic() + LIMIT
    while left := members(process.pid):
        if time.monotonic() > deadline:
            print(f"error: still running {LIMIT:g} seconds after they were killed: {left}", file=sys.stderr, flush=True)
            return
        for pid in left:
            try:
                os.kill(pid, signal.SIGKILL)
            except ProcessLookupError:
                pass
        time.sleep(0.02)
