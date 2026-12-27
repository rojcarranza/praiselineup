#!/usr/bin/env python3
"""Check run by hand (docs/CI-CD.md): every UI test has a saved time in ui_test_times.tsv, and one over a minute says why there.

Why it exists: ui_minutes.py plans a change's UI tests from these times, so a test with none makes the plan wrong, and tests that grew
slow one at a time took a full run of the UI tests past four hours with no one asked why (issue #1298). A test over SLOW_SECONDS on a
device needs a reason in its row, and so does one with no time on either device: what it needs before it runs.

After adding, renaming or slowing a test, run it on both devices and save its times from the logs:
  python3 ios/Tools/ui_minutes.py save <iphone|ipad> <xcodebuild log>
  check_ui_times.py     check the working copy's Swift files in ios/PraiseLineupUITests against ios/Tools/ui_test_times.tsv
Stdlib only, so it needs nothing installed.
"""

import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from nightly_rerun import Tests, suite  # noqa: E402
from ui_minutes import DEVICES, FULL_RUN, ROOT, SHOWN, SLOW_SECONDS, TIMES, read_times, ui_files  # noqa: E402


def findings(files, times):
    """files maps a UI test file's path to its text, times is read_times' answer; one finding for each test or row that breaks the rule."""
    bad, seen = [], set()
    tests = Tests(files)
    for path in sorted(tests.tests):
        for test in tests.tests[path]:
            name = f"{suite(test)}/{test.name}"
            seen.add(name)
            if name not in times:
                line = files[path].count("\n", 0, test.start) + 1
                bad.append(f"{path}:{line}: {name} has no saved time; run it on both devices, then ui_minutes.py save <iphone|ipad> <log> (TECH-SPEC section 16)")
    for name, (seconds, reason, line) in times.items():
        if name == FULL_RUN:
            continue
        slow = [f"{seconds[d]} s on the {SHOWN[d]}" for d in DEVICES if (seconds[d] or 0) > SLOW_SECONDS]
        if name not in seen:
            bad.append(f"{TIMES}:{line}: {name} is no UI test; remove its row, or rename it with the test")
        elif slow and not reason:
            bad.append(f"{TIMES}:{line}: {name} takes {' and '.join(slow)}, over {SLOW_SECONDS} s, with no reason; make it faster or write why it takes so long (TECH-SPEC section 16)")
        elif not reason and not any(seconds.values()):
            bad.append(f"{TIMES}:{line}: {name} has no time on either device and no reason; write what it needs before it runs")
    return bad


def main(root=ROOT):
    bad = findings(ui_files(root), read_times(os.path.join(root, TIMES)))
    print("\n".join(bad))
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main())
