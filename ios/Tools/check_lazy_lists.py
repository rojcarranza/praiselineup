#!/usr/bin/env python3
"""Lint step run by `baseline lint .`: a ForEach over a collection the store keeps goes through PLList, never through a view that builds every row.

Why it exists: a ForEach in a plain stack or a PLListGroup builds and lays out every row it is given. The store's collections (every
listed song, every date, every church event) grow with the church, and each screen that looped over one with a bare ForEach was slow at
its own size and patched on its own (PLS-743, PLS-1116, PLS-1183, PLS-1194). PLList (DesignSystem/Components/Lists.swift) takes the items
and builds a row only as it scrolls near the screen, so a screen cannot forget to be lazy. A ForEach over a short list of the screen's own,
such as a library's tabs, a group's parts or a sheet's options, is not checked: only the names in COLLECTIONS are.

A finding is a `ForEach(` whose first argument, with comments and strings blanked, names a store collection as `store.<name>`,
`library.<name>` or `model.<name>`, or names a local `let` or `var` of the same file that was set from one (`let months = Self.months(store.earlierDates())`,
then `ForEach(months)`). PLList's own file is skipped. Stdlib only, so the gate needs nothing installed.

  check_lazy_lists.py     list the findings of the working copy
"""

import os
import re
import subprocess
import sys

ROOT = subprocess.run(["git", "rev-parse", "--show-toplevel"], capture_output=True, text=True, check=True,
                      cwd=os.path.dirname(os.path.abspath(__file__))).stdout.strip()
APP = "ios/PraiseLineup"
SKIPPED = {"ios/PraiseLineup/DesignSystem/Components/Lists.swift"}
# Every store read that answers a list that grows with the church, by the name a screen reads it by.
COLLECTIONS = [
    "songs", "librarySongs", "openLibrarySongs", "songbookSongs", "setlistChoices", "lineupDates", "earlierDates", "comingChurchEvents",
    "services",
]
# `earlierDates(perGroup:)` is the store's own short answer, two dates a group, and is not a collection that grows with the church.
READ = re.compile(r"(?<![\w.])(?:store|library|model)(?:\.library)?\.(" + "|".join(COLLECTIONS) + r")\b(?!\(perGroup)")


def code_only(text):
    """The text with comments and string contents blanked, keeping line breaks so a line number still names the line."""
    def blank(match):
        return re.sub(r"[^\n]", " ", match.group(0))
    text = re.sub(r'""".*?"""', blank, text, flags=re.S)
    text = re.sub(r"/\*.*?\*/", blank, text, flags=re.S)
    text = re.sub(r"//[^\n]*", blank, text)
    return re.sub(r'"(?:\\.|[^"\\\n])*"', blank, text)


def first_argument(code, start):
    """The text of a call's first argument, from just after its opening parenthesis, ending at the first comma or the closing parenthesis."""
    depth = 0
    for i in range(start, len(code)):
        c = code[i]
        if c in "([{":
            depth += 1
        elif c in ")]}":
            if depth == 0:
                return code[start:i]
            depth -= 1
        elif c == "," and depth == 0:
            return code[start:i]
    return code[start:]


BINDING = re.compile(r"\b(?:let|var)\s+(\w+)\s*(?::[^=\n]*)?=([^\n]*)")


def findings_in(path, text):
    """Each `ForEach(` over a store read, or over a local set from one (or from another such local) in a block that still encloses it."""
    code = code_only(text)
    bad = []
    tainted = []  # (name, brace depth where it was set, the read it came from)
    depth = 0
    offset = 0
    for line in code.split("\n"):
        tainted = [t for t in tainted if t[1] <= depth]
        for binding in BINDING.finditer(line):
            read = READ.search(binding.group(2)) or next(
                (t[2] for t in tainted if re.search(r"(?<![\w.])" + re.escape(t[0]) + r"\b", binding.group(2))), None)
            if read:
                tainted.append((binding.group(1), depth, read))
        for match in re.finditer(r"\bForEach\(", line):
            argument = first_argument(code, offset + match.end())
            read = READ.search(argument) or next(
                (t[2] for t in tainted if re.search(r"(?<![\w.])" + re.escape(t[0]) + r"\b", argument)), None)
            if read:
                number = code.count("\n", 0, offset + match.start()) + 1
                bad.append(f"{path}:{number}: ForEach over {read.group(0)}; draw a list that grows with the church with PLList (DesignSystem/Components/Lists.swift)")
        depth += line.count("{") - line.count("}")
        offset += len(line) + 1
    return bad


def findings(root):
    bad = []
    base = os.path.join(root, APP)
    for folder, _, names in os.walk(base):
        for name in sorted(names):
            if not name.endswith(".swift"):
                continue
            path = os.path.join(folder, name)
            rel = os.path.relpath(path, root).replace(os.sep, "/")
            if rel in SKIPPED:
                continue
            with open(path, encoding="utf-8") as fh:
                bad += findings_in(rel, fh.read())
    return sorted(bad)


def main(root=ROOT, args=()):
    bad = findings(root)
    print("\n".join(bad))
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main(args=sys.argv[1:]))
