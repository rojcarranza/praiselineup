#!/usr/bin/env python3
"""Lists the app's crashes on this Mac with the simulator each one was on, newest last:

    python3 ios/Tools/crash_reports.py [minutes, default 60] [process name, default PraiseLineup]

Every simulator on the Mac sends its apps' crashes to the Mac's own crash reporter, so the newest crash of the app may come from another
run's simulator. Read the simulator a crash names before trusting a crash failure: a crash counts for a run only when it names that
run's simulator. A simulator deleted since (a gate run's copy, a finished task's) has only its id. The same works for a simulator's own
service, such as testmanagerd: python3 ios/Tools/crash_reports.py 600 testmanagerd.

The crash reporter saves its reports in ~/Library/Logs/DiagnosticReports, but stops saving an app's reports once it holds its limit of
them. It still writes each crash, with the path of the app and so the simulator's id, to the Mac's log, so this reads the log too and
says which crashes have no report.
"""
import glob
import json
import os
import plistlib
import re
import subprocess
import sys
import time
from datetime import datetime

MINUTES = float(sys.argv[1]) if len(sys.argv) > 1 else 60
PROCESS = sys.argv[2] if len(sys.argv) > 2 else "PraiseLineup"
REPORTS = os.path.expanduser("~/Library/Logs/DiagnosticReports")
DEVICES = os.path.expanduser("~/Library/Developer/CoreSimulator/Devices")
SIMULATOR = re.compile(r"/CoreSimulator/Devices/([0-9A-F-]{36})/")
# A service of the simulator runtime, such as testmanagerd, runs from the runtime, not from a simulator's folder, so its report names the
# simulator only in its coalition.
COALITION = re.compile(r"^com\.apple\.CoreSimulator\.SimDevice\.([0-9A-F-]{36})$")


def simulator_name(udid):
    """The simulator's name as Xcode shows it, or a note that it is gone."""
    try:
        with open(os.path.join(DEVICES, udid, "device.plist"), "rb") as f:
            return plistlib.load(f)["name"]
    except (OSError, KeyError, plistlib.InvalidFileException):
        return "deleted since"


def from_reports(since):
    """The crashes the Mac saved a report of: one dict each."""
    crashes = []
    for path in glob.glob(os.path.join(REPORTS, PROCESS + "-*.ips")):
        if os.path.getmtime(path) < since:
            continue  # a report is written after its crash, so this one holds an older crash
        try:
            with open(path) as f:
                f.readline()  # a line naming the app, then the report itself as JSON
                report = json.load(f)
        except (OSError, ValueError):
            continue
        if report.get("procName") != PROCESS:
            continue
        caught = datetime.strptime(re.sub(r"\.\d+", "", report["captureTime"]), "%Y-%m-%d %H:%M:%S %z")
        if caught.timestamp() < since:
            continue
        found = SIMULATOR.search(report.get("procPath", "")) or COALITION.search(report.get("coalitionName", ""))
        crashes.append({"time": caught, "pid": report.get("pid"), "simulator": found.group(1) if found else None,
                        "signal": report.get("exception", {}).get("signal", "?"), "report": os.path.basename(path)})
    return crashes


def from_log():
    """The crashes the Mac's log names. Each crash gets a crash reporter process that logs "Parsing corpse data for pid <pid>", then
    "loadStoreInfo … from file:///…/<app>.app/" with the app's path."""
    predicate = ('process == "ReportCrashService" AND '
                 '(eventMessage BEGINSWITH "Parsing corpse data for pid" OR eventMessage BEGINSWITH "loadStoreInfo")')
    try:
        lines = subprocess.run(["log", "show", "--last", f"{int(MINUTES) + 1}m", "--style", "ndjson", "--predicate", predicate],
                               capture_output=True, text=True, timeout=600).stdout.splitlines()
    except (OSError, subprocess.SubprocessError) as error:
        print(f"Could not read the Mac's log: {error}")
        return []
    parsing, crashes = {}, []
    for line in lines:
        try:
            event = json.loads(line)
        except ValueError:
            continue
        message, reporter = event.get("eventMessage", ""), event.get("processID")
        if message.startswith("Parsing corpse data for pid"):
            parsing[reporter] = int(message.rsplit(" ", 1)[1])
        elif f"/{PROCESS}.app/" in message and reporter in parsing:
            found = SIMULATOR.search(message)
            crashes.append({"time": datetime.strptime(event["timestamp"], "%Y-%m-%d %H:%M:%S.%f%z"), "pid": parsing.pop(reporter),
                            "simulator": found.group(1) if found else None, "signal": "?", "report": None})
    return crashes


since = time.time() - MINUTES * 60
saved = from_reports(since)
crashes = list(saved)
for logged in from_log():
    if logged["time"].timestamp() < since:
        continue
    # The same crash as a saved report: same process, caught a few seconds before the log names it.
    if not any(c["pid"] == logged["pid"] and abs((c["time"] - logged["time"]).total_seconds()) < 120 for c in saved):
        crashes.append(logged)

if not crashes:
    print(f"No crash of {PROCESS} in the last {MINUTES:g} minutes.")
for crash in sorted(crashes, key=lambda c: c["time"]):
    udid = crash["simulator"]
    where = f"{simulator_name(udid)} ({udid})" if udid else "the Mac itself"
    report = crash["report"] or "no report saved"
    print(f"{crash['time'].astimezone():%Y-%m-%d %H:%M:%S}  pid {crash['pid']}  {crash['signal']}  {where}  {report}")
