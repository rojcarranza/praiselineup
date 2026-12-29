#!/usr/bin/env python3
"""Check run by hand (docs/CI-CD.md): a unit test spreads work over the cores only through `BoundedParallel` (TECH-SPEC section 16).

Why it exists: `DispatchQueue.concurrentPerform` starts one worker per core at the caller's priority, which is the highest under a test
run. The chart fit test did that for about 150 seconds a pass and stopped the Mac's other simulators meanwhile, which is most likely why
two UI tests failed now and then and passed alone (issue #1263): starved for as long, each can fail there too. `BoundedParallel`
(ios/PraiseLineupTests/Support/BoundedParallel.swift) runs at utility priority on no more processors than the run
declared. A `concurrentPerform` in any other test file fails here; the app's own code is not read, since a person starts its import and it caps its readers.

  check_test_fanout.py     check the working copy's Swift files in ios/PraiseLineupTests and ios/Packages/*/Tests
Stdlib only, so it needs nothing installed.
"""

import os
import re
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from check_test_actors import ROOT, read_folder  # noqa: E402

FANOUT = re.compile(r"\bconcurrentPerform\b")


def findings(files):
    """files maps a path to its text; one finding per line of code that names concurrentPerform."""
    bad = []
    for path, text in sorted(files.items()):
        for number, line in enumerate(text.splitlines(), 1):
            if FANOUT.search(line.split("//", 1)[0]):
                bad.append(f"{path}:{number}: takes every core at the test's priority, which stalls every other simulator on the Mac; use BoundedParallel.perform (TECH-SPEC section 16)")
    return bad


def main(root=ROOT):
    bad = findings(read_folder(root))
    print("\n".join(bad))
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main())
