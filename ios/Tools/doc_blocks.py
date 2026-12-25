#!/usr/bin/env python3
"""Check run by hand (docs/CI-CD.md), and the writer of the lists the code owns (PLS-1234, repeat-patch area 6).

Why it exists: a document that copies a list the code owns (the launch arguments, the UI suites, the line requests)
is wrong the day the list changes. The documents carry each such list between two markers, and this script is the only thing that writes it:

    <!-- generated:ui-suites by ios/Tools/doc_blocks.py; run it with --write -->
    ...
    <!-- /generated:ui-suites -->

  doc_blocks.py            fail for each block whose text differs from what the script writes
  doc_blocks.py --write    rewrite every block of every document (the documents check_doc_facts.py reads); fails on an unknown or unpaired one
Blocks: launch-arguments (the -pl words written in ios/PraiseLineup), ui-suites
(the classes of ios/PraiseLineupUITests) and line-requests (the table of heavy-run sizes in AGENTS.md). A marker pair with a name this script does not know fails too.
Stdlib only, so it needs nothing installed.
"""

import os
import re
import subprocess
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from check_doc_facts import documents, project_files  # noqa: E402

ROOT = subprocess.run(["git", "rev-parse", "--show-toplevel"], capture_output=True, text=True, check=True,
                      cwd=os.path.dirname(os.path.abspath(__file__))).stdout.strip()
OPEN = "<!-- generated:{name} by ios/Tools/doc_blocks.py; run it with --write -->"
BLOCK = re.compile(r"(<!-- generated:([\w-]+) by ios/Tools/doc_blocks\.py[^>]*-->\n)(.*?)(<!-- /generated:\2 -->)", re.S)
STRAY = re.compile(r"<!-- /?generated:([\w-]+)")
LAUNCH = re.compile(r"(?<![\w-])-pl[A-Z]\w*")
UI_SUITE = re.compile(r"^(?:final )?class (\w+): (?:UITestCase|XCTestCase)", re.M)


def read(root, *parts):
    with open(os.path.join(root, *parts), encoding="utf-8") as fh:
        return fh.read()


def swift_files(root, folder):
    for base, _, names in os.walk(os.path.join(root, folder)):
        for name in sorted(names):
            if name.endswith(".swift"):
                yield os.path.join(base, name)


def launch_arguments(root):
    found = set()
    for path in swift_files(root, "ios/PraiseLineup"):
        with open(path, encoding="utf-8") as fh:
            found.update(LAUNCH.findall(fh.read()))
    return "".join(f"- `{word}`\n" for word in sorted(found))


def ui_suites(root):
    found = set()
    for path in swift_files(root, "ios/PraiseLineupUITests"):
        with open(path, encoding="utf-8") as fh:
            found.update(UI_SUITE.findall(fh.read()))
    return "".join(f"- `{name}`\n" for name in sorted(found))


def line_requests(root):
    table = re.search(r"^\| Run \| `--processors` \| `--memory-mib` \|\n(?:\|.*\n)+", read(root, "AGENTS.md"), re.M)
    if not table:
        sys.exit("AGENTS.md: no table that starts `| Run | `--processors` | `--memory-mib` |`, which block `line-requests` copies")
    return table.group(0)


MAKERS = {"launch-arguments": launch_arguments, "ui-suites": ui_suites, "line-requests": line_requests}


def document_paths(root):
    return documents(project_files(root))


def rewrite(root, path, text):
    """The document text with every known block rewritten, and the findings of the text as it was."""
    bad = []

    def replace(match):
        name = match.group(2)
        line = text.count("\n", 0, match.start()) + 1
        if name not in MAKERS:
            bad.append(f"{path}:{line}: block `{name}` is not one this script writes ({', '.join(MAKERS)})")
            return match.group(0)
        body = MAKERS[name](root)
        if body != match.group(3):
            bad.append(f"{path}:{line}: block `{name}` differs from the tree; run python3 ios/Tools/doc_blocks.py --write")
        return match.group(1) + body + match.group(4)

    new = BLOCK.sub(replace, text)
    if len(STRAY.findall(new)) != 2 * len(BLOCK.findall(new)):
        bad.append(f"{path}:1: a generated marker has no matching pair")
    return new, bad


def main(root=ROOT, args=()):
    bad = []
    for path in document_paths(root):
        text = read(root, path)
        new, found = rewrite(root, path, text)
        bad += found
        if "--write" in args and new != text:
            with open(os.path.join(root, path), "w", encoding="utf-8") as fh:
                fh.write(new)
    if "--write" in args:
        bad = [line for line in bad if "differs from the tree" not in line]
    if bad:
        print("\n".join(bad))
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main(args=sys.argv[1:]))
