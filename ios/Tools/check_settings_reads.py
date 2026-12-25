#!/usr/bin/env python3
"""Check run by hand (docs/CI-CD.md): the app reads and saves its settings in the launch's data root, never in the standard defaults (issue #1288).

Why it exists: a UI test launches the app on a data root of its own (`-plDataRoot <id>`), whose settings are in a UserDefaults suite no other
test uses. `UserDefaults.standard`, and an `@AppStorage` with no store, reach the app's one standard suite instead, so what one test saved
there is still there in the next. `DataRoot.defaults` is the root's suite, or the standard one in a launch with no root, and it reads launch
arguments too, so a new `-pl` argument needs no exception.

A finding is one use, not one line, in the code of the app, its extensions, ios/Shared or a package's Sources:
- `UserDefaults.standard`;
- the same value written as a bare `.standard`: in `UserDefaults = .standard`, or after `??` where a `UserDefaults` is declared or made;
- `@AppStorage` with no `store:`, or with `store: .standard` or `store: nil`, which both mean the standard defaults.
A bare `.standard` whose type only the compiler can tell, such as `run(.standard)`, is not seen. A use inside a string is one, since an
interpolation runs. The two files that make the data root are skipped, and so are the tests, which make suites of their own.
The uses from before this check are listed in ios/Tools/known_findings.tsv, per file, and may shrink but not grow.

  check_settings_reads.py          list the uses the list does not allow
  check_settings_reads.py --all    list every use, the allowed ones too
Stdlib only, so it needs nothing installed.
"""

import os
import re
import subprocess
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from known_findings import new_findings  # noqa: E402

ROOT = subprocess.run(["git", "rev-parse", "--show-toplevel"], capture_output=True, text=True, check=True,
                      cwd=os.path.dirname(os.path.abspath(__file__))).stdout.strip()
FOLDERS = ["ios/PraiseLineup", "ios/PraiseLineupWidget", "ios/PraiseLineupNotifications", "ios/PraiseLineupShare", "ios/Shared"]
PACKAGES = "ios/Packages"
DATA_ROOT = {"ios/Packages/Domain/Sources/Domain/DataRoot.swift", "ios/PraiseLineup/Account/LaunchDataRoot.swift"}

# Strings are matched only so that a `//` inside one, as in an address, does not read as a comment.
STRING_OR_COMMENT = re.compile(r'""".*?"""|"(?:\\.|[^"\\\n])*"|/\*.*?\*/|//[^\n]*', re.S)
ARGUMENTS = r"(?:[^()]|\([^()]*\))*"
STANDARD = [
    re.compile(r"\bUserDefaults\s*\.\s*standard\b"),
    # The value of a declaration ends at a comma, a brace or the end of its line, unless the next line goes on with `??`.
    re.compile(r"\bUserDefaults[?!]?\s*=\s*(?:[^,{}\n]|\n(?=\s*\?\?))*?(?<![\w)\]?!])\.standard\b"),
    re.compile(r"\bUserDefaults\s*\(" + ARGUMENTS + r"\)\s*\?\?\s*\.standard\b"),
]
APP_STORAGE = re.compile(r"@AppStorage\b(?!\s*\(" + ARGUMENTS + r"\bstore:(?!\s*(?:\.standard|nil)\b))")
ADVICE = "read or save it through DataRoot.defaults, which holds launch arguments too, or take the UserDefaults as a parameter"


def without_comments(text):
    """The text with comments blanked, keeping line breaks so a line number still names the line."""
    def keep_strings(match):
        return match.group(0) if match.group(0).startswith('"') else re.sub(r"[^\n]", " ", match.group(0))
    return STRING_OR_COMMENT.sub(keep_strings, text)


def findings_in(path, text):
    code = without_comments(text)
    # Two patterns can meet at one `.standard`, so a use is known by where it ends.
    uses = {match.end(): "UserDefaults.standard" for pattern in STANDARD for match in pattern.finditer(code)}
    uses.update({match.end(): "@AppStorage on the standard defaults" for match in APP_STORAGE.finditer(code)})
    return [f"{path}:{code.count(chr(10), 0, end) + 1}: {what} is outside the UI tests' data root; {ADVICE} (docs/TECH-SPEC.md section 16)"
            for end, what in sorted(uses.items())]


def folders(root):
    packages = os.path.join(root, PACKAGES)
    names = sorted(os.listdir(packages)) if os.path.isdir(packages) else []
    return FOLDERS + [f"{PACKAGES}/{name}/Sources" for name in names]


def findings(root):
    files = {}
    for top in folders(root):
        for folder, _, names in os.walk(os.path.join(root, top)):
            for name in names:
                full = os.path.join(folder, name)
                path = os.path.relpath(full, root).replace(os.sep, "/")
                if name.endswith(".swift") and path not in DATA_ROOT:
                    with open(full, encoding="utf-8") as fh:
                        files[path] = fh.read()
    return [line for path, text in sorted(files.items()) for line in findings_in(path, text)]


def main(root=ROOT, args=()):
    bad = findings(root)
    if "--all" in args:
        print("\n".join(bad))
        return 0
    bad = new_findings(root, "settings-reads", bad)
    print("\n".join(bad))
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main(args=sys.argv[1:]))
