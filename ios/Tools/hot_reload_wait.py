#!/usr/bin/env python3
"""Waits on a hot reload session (ios/Tools/hot_reload.sh) by reading the events the injected dylib writes, one JSON line each.

  hot_reload_wait.py reload <file.swift> --dir <session folder> [--timeout <seconds>]
      Blocks until the save of <file.swift> has been handled: the first reload of that file that began after its last change.
      Exit 0: reloaded, the screen shows the new code.
      Exit 1: the edit does not compile; prints each error as path:line:column: error: message.
      Exit 2: a rebuild is needed (hot_reload.sh start); prints why, and the views whose shape changed.
      Exit 3: nothing came back in time; prints a hint.
  hot_reload_wait.py event <name> --dir <session folder> --since <seconds since 1970> [--timeout <seconds>]
      Blocks until an event of that name at or after --since (the launcher waits for ready and pill-hidden). Exit 0, or 3 on timeout.

The session folder holds events.jsonl, from the dylib, and output.txt, the app's standard output, where InjectionLite prints the
compiler's errors: its failed event carries none.
"""

import argparse
import json
import os
import re
import sys
import time

RELOADED, COMPILE_ERRORS, REBUILD, TIMEOUT = 0, 1, 2, 3
OUTCOMES = ("reloaded", "failed", "rebuild")
ERROR = re.compile(r"^(/[^\n]+?\.swift):(\d+):(\d+): error: (.*)$", re.MULTILINE)
FAILED_MARKER = "Compilation failed:"


def read_events(path):
    """The events written so far; a line the dylib is still writing is left for the next read."""
    try:
        with open(path, encoding="utf-8") as events:
            text = events.read()
    except FileNotFoundError:
        return []
    lines = text.split("\n")[:-1]
    return [json.loads(line) for line in lines if line.strip()]


def outcome(events, name, changed_at):
    """The first outcome for the file called name whose compile began at or after changed_at, or None while there is none."""
    started = False
    for event in events:
        if event.get("file") != name:
            continue
        if event["event"] == "compiling" and event["t"] >= changed_at:
            started = True
        elif started and event["event"] in OUTCOMES:
            return event
    return None


def compile_errors(output):
    """The errors of the last failed compile in the app's output, as path:line:column: error: message, each once."""
    at = output.rfind(FAILED_MARKER)
    if at < 0:
        return []
    found = []
    for match in ERROR.finditer(output, at):
        line = "{}:{}:{}: error: {}".format(*match.groups())
        if line not in found:
            found.append(line)
    return found


def report(event, output):
    """The exit code and the lines to print for an outcome event."""
    if event["event"] == "reloaded":
        return RELOADED, [f"reloaded {event['file']} in {event['ms']} ms"]
    if event["event"] == "failed":
        errors = compile_errors(output)
        return COMPILE_ERRORS, errors or [f"{event['file']} does not compile; the errors were not in the app's output"]
    lines = [f"rebuild needed: {event['reason']}"] + [f"  {view}" for view in event.get("views", [])]
    return REBUILD, lines + ["run hot_reload.sh start to rebuild and relaunch"]


def timeout_hint(events, path, name, changed_at, output):
    """Why nothing came back, from what the session did write."""
    if not any(event["event"] == "ready" for event in events):
        return "no hot reload session is ready in this folder: start one with sh ios/Tools/hot_reload.sh start"
    if f"Could not locate command for {path}" in output:
        return f"{name} is not in the last build (a new file?): run hot_reload.sh start to rebuild"
    if any(event.get("file") == name and event["event"] == "compiling" and event["t"] >= changed_at for event in events):
        return f"{name} began compiling but nothing finished: read output.txt in the session folder"
    return (
        f"no reload of {name} began after its last change: only Swift files inside the working copy reload, and only "
        "after the session printed ready"
    )


def read_text(path):
    try:
        with open(path, encoding="utf-8", errors="replace") as text:
            return text.read()
    except FileNotFoundError:
        return ""


def wait_reload(args):
    path = os.path.abspath(args.file)
    name = os.path.basename(path)
    changed_at = os.stat(path).st_mtime
    events_path = os.path.join(args.dir, "events.jsonl")
    output_path = os.path.join(args.dir, "output.txt")
    deadline = time.monotonic() + args.timeout
    while True:
        event = outcome(read_events(events_path), name, changed_at)
        if event:
            code, lines = report(event, read_text(output_path))
            print("\n".join(lines))
            return code
        if time.monotonic() > deadline:
            print(timeout_hint(read_events(events_path), path, name, changed_at, read_text(output_path)))
            return TIMEOUT
        time.sleep(0.05)


def wait_event(args):
    events_path = os.path.join(args.dir, "events.jsonl")
    deadline = time.monotonic() + args.timeout
    while not any(event["event"] == args.name and event["t"] >= args.since for event in read_events(events_path)):
        if time.monotonic() > deadline:
            print(f"no {args.name} event within {args.timeout:g} s: read errors.txt and output.txt in {args.dir}")
            return TIMEOUT
        time.sleep(0.05)
    return 0


def main():
    parser = argparse.ArgumentParser(description="Wait on a hot reload session (ios/Tools/hot_reload.sh).")
    commands = parser.add_subparsers(dest="command", required=True)
    reload = commands.add_parser("reload")
    reload.add_argument("file")
    reload.add_argument("--dir", required=True)
    reload.add_argument("--timeout", type=float, default=30)
    event = commands.add_parser("event")
    event.add_argument("name")
    event.add_argument("--dir", required=True)
    event.add_argument("--since", type=float, required=True)
    event.add_argument("--timeout", type=float, default=60)
    args = parser.parse_args()
    return wait_reload(args) if args.command == "reload" else wait_event(args)


if __name__ == "__main__":
    sys.exit(main())
