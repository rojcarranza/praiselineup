#!/usr/bin/env python3
"""Check run by hand (docs/CI-CD.md): a folder of the app references only folders below it (docs/ARCHITECTURE.md, "Folder order").

Why it exists: the app is one Swift module, so the compiler allows any folder to use any type. Without a check, the folders that hold the
rules grow references to the folders that hold screens and services, and they cannot be moved into a package of their own (item 5 of PLS-1091).
ChordKit, ChordDiagrams, PracticeAudio and Domain are packages now (ios/Packages), under every folder here, and the compiler refuses a
reference from them to the app. ORDER below is the order of the folders left in the app, lowest first; the same list is in the document.

A reference is a name declared at the top of a file in another folder (a struct, class, enum, protocol, actor, typealias, function,
constant or variable that is not private) and written in code, not in a comment or a string, in a file of a folder below it. Each file
and name is one finding. A name declared in two folders is skipped, since the module cannot tell which one a file means.
Findings the project had when this check was added are listed in ios/Tools/known_findings.tsv, per file, and may shrink but not grow.

  check_folder_order.py            list the findings of the working copy
  check_folder_order.py --report   the same findings counted for each pair of folders, most first
Stdlib only, so it needs nothing installed.
"""

import collections
import os
import re
import subprocess
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from known_findings import new_findings  # noqa: E402

ROOT = subprocess.run(["git", "rev-parse", "--show-toplevel"], capture_output=True, text=True, check=True,
                      cwd=os.path.dirname(os.path.abspath(__file__))).stdout.strip()
APP = "ios/PraiseLineup"
# Lowest first: a folder may use the folders before it in this list, never the ones after it.
ORDER = [
    "Import", "Account", "Diagnostics", "Purchase", "DesignSystem", "Store", "Listen", "Sync", "Notifications", "KeyFinder", "Analytics",
    "Screens", "App",
]
DECLARATION = re.compile(
    r"^(?:@\w+(?:\([^)]*\))?[ \t]+)*(?:(?:public|internal|final|indirect|nonisolated)[ \t]+)*"
    r"(?:struct|class|enum|protocol|actor|typealias|func|let|var)[ \t]+([A-Za-z_]\w*)", re.M)
IDENTIFIER = re.compile(r"[A-Za-z_]\w*")


def code_only(text):
    """The text with comments and string contents blanked, keeping line breaks so a line number still names the line."""
    def blank(match):
        return re.sub(r"[^\n]", " ", match.group(0))
    text = re.sub(r'""".*?"""', blank, text, flags=re.S)
    text = re.sub(r"/\*.*?\*/", blank, text, flags=re.S)
    text = re.sub(r"//[^\n]*", blank, text)
    return re.sub(r'"(?:\\.|[^"\\\n])*"', blank, text)


def read_app(root):
    """Every Swift file under the app folder of a working copy: path from its top, then the folder and the code of the file."""
    files = {}
    base = os.path.join(root, APP)
    for folder, _, names in os.walk(base):
        for name in sorted(names):
            if name.endswith(".swift"):
                path = os.path.join(folder, name)
                rel = os.path.relpath(path, root).replace(os.sep, "/")
                top = os.path.relpath(path, base).split(os.sep)[0]
                with open(path, encoding="utf-8") as fh:
                    files[rel] = (top, code_only(fh.read()))
    return files


def findings(files):
    """files maps a path to (folder, code). One finding per file and name that reaches a folder above its own."""
    rank = {name: i for i, name in enumerate(ORDER)}
    bad = []
    declared = collections.defaultdict(set)
    for path, (folder, code) in sorted(files.items()):
        if folder not in rank:
            bad.append(f"{path}:1: folder {folder} is not in the folder order; add it to ORDER in ios/Tools/check_folder_order.py and to docs/ARCHITECTURE.md")
            continue
        for match in DECLARATION.finditer(code):
            declared[match.group(1)].add(folder)
    owner = {name: next(iter(folders)) for name, folders in declared.items() if len(folders) == 1}
    for path, (folder, code) in sorted(files.items()):
        if folder not in rank:
            continue
        seen = set()
        for number, line in enumerate(code.split("\n"), 1):
            for name in IDENTIFIER.findall(line):
                if name in seen or name not in owner or rank[owner[name]] <= rank[folder]:
                    continue
                seen.add(name)
                bad.append(f"{path}:{number}: {folder} uses {name} from {owner[name]}, which is above it (docs/ARCHITECTURE.md, Folder order)")
    return bad


def report(bad):
    """Findings counted for each pair of folders, most first."""
    pairs = collections.Counter()
    for line in bad:
        match = re.search(r": (\w+) uses \w+ from (\w+), which is above it", line)
        if match:
            pairs[(match.group(1), match.group(2))] += 1
    lines = [f"{count:4d}  {low} -> {high}" for (low, high), count in pairs.most_common()]
    return lines + [f"{sum(pairs.values()):4d}  upward references in {len(pairs)} pairs of folders"]


def main(root=ROOT, args=()):
    bad = findings(read_app(root))
    if "--report" in args:
        print("\n".join(report(bad)))
        return 0
    bad = new_findings(root, "folder-order", bad)
    print("\n".join(bad))
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main(args=sys.argv[1:]))
