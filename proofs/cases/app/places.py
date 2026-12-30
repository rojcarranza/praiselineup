#!/usr/bin/env python3
"""Finds every line of the app that keeps something, and fails when places.tsv does not say which place it writes.

places.tsv lists each place the app keeps something, what each way out leaves of it, and the lines that write it, each as
<file name>:<the call's words>. NothingLeftReplay fills those places and plays the ways out, and fails for a place in the table it does
not fill. So a new setting or file cannot be forgotten: its line is in no row until somebody says what a sign-out does with it.
"""

import re
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
IOS = HERE.parents[2] / "ios"
FOLDERS = ["PraiseLineup", "PraiseLineupShare", "PraiseLineupNotifications", "PraiseLineupWidget", "Shared", "Packages"]

# Each call that makes something outlive the app. The first group is what names the place.
WRITES = [
    r"\.(?:set|setValue)\((?:(?!\.set)[^;{}]){0,300}?forKey:\s*((?:[^()\n]|\([^()\n]*\))+)\)",
    r"\.setPersistentDomain\(([^\n]*)",
    r"@(?:AppStorage|SceneStorage)\(([^,)\n]+)",
    r"(NSUbiquitousKeyValueStore)",
    r"\b(SecItemAdd|SecItemUpdate)\(",
    r"\.(write\(\s*to(?:File)?: [^,)\n]+)",
    r"\.((?:moveItem|copyItem|createDirectory|replaceItem|replaceItemAt|linkItem)\([^,)\n]+)",
    r"\.(createFile\([^,)\n]+)",
    r"\b(FileHandle\(for(?:Writing|Updating)[^,)\n]*)",
    r"\b(OutputStream\([^,)\n]*)",
    r"\b(URLSession\.shared)\b",
    r"\b(URLSessionConfiguration\.(?:default|background))\b",
    r"\b(WKWebsiteDataStore\.default|WKWebViewConfiguration\(\)|WKWebView\()",
    r"\.(storeCachedResponse|setCookie)\(",
    r"\b(ModelContainer|NSPersistentContainer|CSSearchableItem|CSSearchableIndex)\b",
    r"\.(setBadgeCount)\(",
    r"\.(save\(event)",
    r"\b(UNNotificationRequest)\(",
    r"\b(Activity\.request|Activity<[^>]+>\.request)\(",
    r"\b(UIPasteboard\.general\.\w+ = )",
]


def writes() -> dict[str, str]:
    """Each write as places.tsv names it, with where it is. The second of the same words in a file ends in #2."""
    found = {}
    for folder in FOLDERS:
        for path in sorted((IOS / folder).rglob("*.swift")):
            if {"Tests", ".build"} & set(path.parts):
                continue
            text = "\n".join("" if line.lstrip().startswith("//") else line for line in path.read_text().split("\n"))
            for pattern in WRITES:
                for match in re.finditer(pattern, text):
                    line = text.count("\n", 0, match.start()) + 1
                    words = re.sub(r"\(\s+", "(", match.group(1).strip())
                    name = base = f"{path.name}:{words}"
                    count = 1
                    while name in found:
                        count += 1
                        name = f"{base} #{count}"
                    found[name] = f"{path.relative_to(IOS.parent)}:{line}"
    return found


def main() -> int:
    found = writes()
    if "--list" in sys.argv:
        print("\n".join(f"{name}\t{where}" for name, where in found.items()))
        return 0
    rows = [line.split("\t") for line in (HERE / "places.tsv").read_text().splitlines()[1:]]
    named = {name: row[0] for row in rows for name in row[5].split(" | ") if name}
    faults = [f"{where} keeps something, and no row of proofs/cases/app/places.tsv names {name}" for name, where in found.items() if name not in named]
    faults += [f"proofs/cases/app/places.tsv: nothing in the app is {name} any more ({place})" for name, place in named.items() if name not in found]
    faults += [f"proofs/cases/app/places.tsv: no line is named for {row[0]}" for row in rows if not row[5]]
    if len(found) < 40:
        faults.append(f"only {len(found)} writes were found, so the search itself is broken")
    print("\n".join(faults), end="\n" if faults else "", file=sys.stderr)
    return 1 if faults else 0


if __name__ == "__main__":
    sys.exit(main())
