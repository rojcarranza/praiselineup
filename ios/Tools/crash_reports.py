#!/usr/bin/env python3
"""Lists the app's crash reports on this Mac with the simulator each one came from, newest last:

    python3 ios/Tools/crash_reports.py [minutes, default 60] [process name, default PraiseEverywhere]

Every simulator on the Mac writes its apps' crash reports to the same folder, ~/Library/Logs/DiagnosticReports, so the newest report of
the app may come from another run's simulator. Read the simulator a report names before trusting a crash failure: a report counts for
a run only when it names that run's simulator. A simulator deleted since (a gate run's copy, a finished task's) has only its id.
"""
import glob
import json
import os
import plistlib
import re
import sys
import time
from datetime import datetime

MINUTES = float(sys.argv[1]) if len(sys.argv) > 1 else 60
PROCESS = sys.argv[2] if len(sys.argv) > 2 else "PraiseEverywhere"
REPORTS = os.path.expanduser("~/Library/Logs/DiagnosticReports")
DEVICES = os.path.expanduser("~/Library/Developer/CoreSimulator/Devices")


def simulator_name(udid):
    """The simulator's name as Xcode shows it, or a note that it is gone."""
    try:
        with open(os.path.join(DEVICES, udid, "device.plist"), "rb") as f:
            return plistlib.load(f)["name"]
    except (OSError, KeyError, plistlib.InvalidFileException):
        return "deleted since"


since = time.time() - MINUTES * 60
rows = []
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
    found = re.search(r"/CoreSimulator/Devices/([0-9A-F-]{36})/", report.get("procPath", ""))
    where = f"{simulator_name(found.group(1))} ({found.group(1)})" if found else "the Mac itself"
    signal = report.get("exception", {}).get("signal", "?")
    rows.append((caught, f"{caught.astimezone():%Y-%m-%d %H:%M:%S}  pid {report.get('pid')}  {signal}  {where}  {os.path.basename(path)}"))

if not rows:
    print(f"No crash report of {PROCESS} in the last {MINUTES:g} minutes.")
for _, row in sorted(rows):
    print(row)
