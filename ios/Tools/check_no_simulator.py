#!/usr/bin/env python3
"""Check run by hand (docs/CI-CD.md): the list of tests that need a simulator, tests.simulatorOnly in .simless.json, matches the tests.

Why it exists: no_simulator_tests.sh leaves the listed tests out. A row whose test was renamed or deleted leaves nothing out, so the
test fails there under its new name, and a row with no reason cannot be judged when the test could come off the list. The file could also
switch simless to the mode that signs with the person's certificate, which this project does not use.

  check_no_simulator.py     check .simless.json against the Swift files of its test targets
Stdlib only, so it needs nothing installed.
"""

import json
import os
import re
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
SETTINGS = ".simless.json"
TARGETS = {"PraiseLineupTests": "ios/PraiseLineupTests"}
SUITE = re.compile(r"^(?:@\w+(?:\([^)\n]*\))?\s+|\w+\s+)*?(?:class|struct|enum|actor|extension)\s+(\w+)", re.MULTILINE)


def suites(files):
    """Each top-level type's name with the functions written in its body or its extensions."""
    found = {}
    for text in files.values():
        starts = list(SUITE.finditer(text))
        for start, end in zip(starts, [m.start() for m in starts[1:]] + [len(text)]):
            found.setdefault(start.group(1), set()).update(re.findall(r"\bfunc\s+`?([^`(\n]+)`?\(", text[start.start():end]))
    return found


def findings(settings, targets):
    """settings is .simless.json's content; targets maps a test target to its suites. One finding per fault."""
    bad = []
    if settings.get("mode", "native") != "native":
        bad.append(f"{SETTINGS}: mode must stay native; the other one signs with the person's certificate")
    if "team" in settings:
        bad.append(f"{SETTINGS}: remove team, which only signing uses")
    for name, reason in sorted(settings.get("tests", {}).get("simulatorOnly", {}).items()):
        target, _, rest = name.partition("/")
        suite, _, test = rest.partition("/")
        if not reason.strip():
            bad.append(f"{SETTINGS}: {name} has no reason; say what it needs from a simulator")
        if target not in targets or suite not in targets[target]:
            bad.append(f"{SETTINGS}: {name} names no suite of {' or '.join(targets)}; remove the row, or rename it with the suite")
        elif test and re.sub(r"\(.*", "", test) not in targets[target][suite]:
            bad.append(f"{SETTINGS}: {name} names no test; remove the row, or rename it with the test")
    return bad


def read_target(folder):
    files = {}
    for top, _, names in os.walk(folder):
        for name in names:
            if name.endswith(".swift"):
                with open(os.path.join(top, name), encoding="utf-8") as fh:
                    files[os.path.join(top, name)] = fh.read()
    return suites(files)


def main(root=ROOT):
    with open(os.path.join(root, SETTINGS), encoding="utf-8") as fh:
        settings = json.load(fh)
    bad = findings(settings, {target: read_target(os.path.join(root, folder)) for target, folder in TARGETS.items()})
    print("\n".join(bad), end="\n" if bad else "")
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main())
