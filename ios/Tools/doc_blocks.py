#!/usr/bin/env python3
"""Lint step run by `baseline lint .`, and the writer of the lists the code owns (PLS-1234, repeat-patch area 6).

Why it exists: a document that copies a list the code owns (the tests the gate runs, the lint steps, the launch arguments, the UI suites)
is wrong the day the list changes. The documents carry each such list between two markers, and this script is the only thing that writes it:

    <!-- generated:extra-tests by ios/Tools/doc_blocks.py; run it with --write -->
    ...
    <!-- /generated:extra-tests -->

  doc_blocks.py            fail for each block whose text differs from what the script writes (the lint step)
  doc_blocks.py --write    rewrite every block of every document
Blocks: extra-tests and lint-steps (from .baseline/profile.json), launch-arguments (the -pl words written in ios/PraiseLineup) and ui-suites
(the classes of ios/PraiseLineupUITests). A marker pair with a name this script does not know fails too.
Stdlib only, so the gate needs nothing installed.
"""

import json
import os
import re
import subprocess
import sys

ROOT = subprocess.run(["git", "rev-parse", "--show-toplevel"], capture_output=True, text=True, check=True,
                      cwd=os.path.dirname(os.path.abspath(__file__))).stdout.strip()
OPEN = "<!-- generated:{name} by ios/Tools/doc_blocks.py; run it with --write -->"
BLOCK = re.compile(r"(<!-- generated:([\w-]+) by ios/Tools/doc_blocks\.py[^>]*-->\n)(.*?)(<!-- /generated:\2 -->)", re.S)
STRAY = re.compile(r"<!-- /?generated:([\w-]+)")
DOCUMENTS = ["README.md", "ios/README.md", "AGENTS.md", "docs", ".claude/skills"]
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


def extra_tests(root):
    profile = json.loads(read(root, ".baseline", "profile.json"))
    return "\n".join(f"- `{command}`" for command in profile["extra_tests"]) + "\n"


def lint_steps(root):
    steps = json.loads(read(root, ".baseline", "profile.json"))["lint_steps"]
    return "\n".join(f"- `{name}`: `{command}`" for name, command in steps.items()) + "\n"


def launch_arguments(root):
    found = set()
    for path in swift_files(root, "ios/PraiseLineup"):
        with open(path, encoding="utf-8") as fh:
            found.update(LAUNCH.findall(fh.read()))
    return ", ".join(f"`{word}`" for word in sorted(found)) + "\n"


def ui_suites(root):
    found = set()
    for path in swift_files(root, "ios/PraiseLineupUITests"):
        with open(path, encoding="utf-8") as fh:
            found.update(UI_SUITE.findall(fh.read()))
    return ", ".join(f"`{name}`" for name in sorted(found)) + "\n"


MAKERS = {"extra-tests": extra_tests, "lint-steps": lint_steps, "launch-arguments": launch_arguments, "ui-suites": ui_suites}


def document_paths(root):
    paths = []
    for entry in DOCUMENTS:
        full = os.path.join(root, entry)
        if os.path.isfile(full):
            paths.append(entry)
        for base, _, names in os.walk(full) if os.path.isdir(full) else []:
            if entry == "docs" and base != full:
                continue
            paths += [os.path.relpath(os.path.join(base, n), root).replace(os.sep, "/") for n in sorted(names) if n.endswith(".md")]
    return paths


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
        return 0
    if bad:
        print("\n".join(bad))
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main(args=sys.argv[1:]))
