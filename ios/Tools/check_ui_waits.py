#!/usr/bin/env python3
"""Check run by hand (docs/CI-CD.md): no UI test waits a fixed time over 10 seconds, sets launch arguments itself, presses a key with
`typeKey` or waits for an element with `waitForExistence` (TECH-SPEC section 16).

Why it exists: the server suites slept 25 and 35 seconds to let a save or a sync round finish, which made every run slow and still
raced on a loaded Mac. A UI test waits for what it needs instead: `waitUntilIdle()` and `waitForSyncRound()` read the app's
`pl-idle` element, and a request the slow proxy held is waited for through the proxy's `.inflight` file. A fixed wait of 10 seconds
or less, for a screen to settle, stays allowed. A longer one fails here.

A UI test starts the app only through `UITestCase.launch(LaunchScenario)`, which gives it its own data root: an assignment to
`launchArguments` or `launchEnvironment` in any file but LaunchScenario.swift fails here too, so a launch cannot skip the root.

A UI test presses a key only through `XCUIElement.press` (KeyPresses.swift), which sends a harmless key first and waits for the effect:
a `typeKey` in any other file fails, since a simulator loses a key press now and then (issue #1297).

A UI test waits for an element only through `XCUIElement.appears(within:)` (ElementWait.swift), which looks at once: XCTest's
`waitForExistence` looks first a second after it is called, so any use of it fails (issue #1293).

A fixed wait is `Thread.sleep(forTimeInterval:)`, `sleep(`, `usleep(`, `Task.sleep` and a run loop run until a time that many seconds on.
  check_ui_waits.py     check the working copy's Swift files in ios/PraiseLineupUITests
Stdlib only, so it needs nothing installed.
"""

import os
import re
import subprocess
import sys

ROOT = subprocess.run(["git", "rev-parse", "--show-toplevel"], capture_output=True, text=True, check=True,
                      cwd=os.path.dirname(os.path.abspath(__file__))).stdout.strip()
FOLDER = "ios/PraiseLineupUITests/"
LIMIT_SECONDS = 10
LAUNCH_FILE = "ios/PraiseLineupUITests/LaunchScenario.swift"
LAUNCH_SETTING = re.compile(r"\blaunch(?:Arguments|Environment)\b\s*(?:\[[^\]]*\]\s*)?(?:=|\+=|\.(?:append|removeAll|insert|remove)\b)")
KEY_FILE = "ios/PraiseLineupUITests/KeyPresses.swift"
KEY_PRESS = re.compile(r"\btypeKey\b")
LATE_LOOK = re.compile(r"\bwaitForExistence\b")
NUMBER = r"(\d+(?:_\d+)*(?:\.\d+)?)"
# Each pattern captures the wait as a number, with the factor that turns it into seconds.
PATTERNS = [
    (re.compile(r"\bThread\.sleep\(\s*forTimeInterval:\s*" + NUMBER), 1.0),
    (re.compile(r"(?<![\w.])sleep\(\s*" + NUMBER + r"\s*\)"), 1.0),
    (re.compile(r"\busleep\(\s*" + NUMBER), 1e-6),
    (re.compile(r"\bTask\.sleep\(\s*(?:for:\s*\.seconds\(|nanoseconds:\s*)" + NUMBER), None),
    (re.compile(r"RunLoop\.\w+\.run\(until:\s*Date\(\)\.addingTimeInterval\(\s*" + NUMBER), 1.0),
]


def seconds(pattern_factor, match):
    pattern, factor = pattern_factor
    value = float(match.group(1).replace("_", ""))
    if factor is None:
        return value / 1e9 if "nanoseconds" in match.group(0) else value
    return value * factor


def findings(files):
    """files maps a path to its text; one finding per line that breaks a rule."""
    bad = []
    for path, text in sorted(files.items()):
        for number, line in enumerate(text.splitlines(), 1):
            if line.lstrip().startswith("//"):
                continue
            if path != LAUNCH_FILE and LAUNCH_SETTING.search(line):
                bad.append(f"{path}:{number}: sets launch arguments itself; start the app with UITestCase.launch(LaunchScenario(...)) so it gets its own data root (TECH-SPEC section 16)")
            if path != KEY_FILE and KEY_PRESS.search(line):
                bad.append(f"{path}:{number}: presses a key with typeKey; use press(_:modifiers:until:reached:) (KeyPresses.swift), which sends a harmless key first and waits for the effect (TECH-SPEC section 16)")
            if LATE_LOOK.search(line):
                bad.append(f"{path}:{number}: waits with waitForExistence, which looks first after a second; use appears(within:) (ElementWait.swift), which looks at once (TECH-SPEC section 16)")
            for entry in PATTERNS:
                for match in entry[0].finditer(line):
                    if seconds(entry, match) > LIMIT_SECONDS:
                        bad.append(f"{path}:{number}: fixed wait over {LIMIT_SECONDS} s; wait for what the test needs: waitUntilIdle(), waitForSyncRound() or the proxy's .inflight file (TECH-SPEC section 16)")
    return bad


def read_folder(root):
    files = {}
    for folder, _, names in os.walk(os.path.join(root, FOLDER)):
        for name in names:
            if name.endswith(".swift"):
                full = os.path.join(folder, name)
                with open(full, encoding="utf-8") as fh:
                    files[os.path.relpath(full, root).replace(os.sep, "/")] = fh.read()
    return files


def main(root=ROOT):
    bad = findings(read_folder(root))
    print("\n".join(bad))
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main())
