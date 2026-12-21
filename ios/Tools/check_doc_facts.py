#!/usr/bin/env python3
"""Lint step run by `baseline lint .`: a document names only things the tree has (PLS-1234, repeat-patch area 6).

Why it exists: 21 commits in one week only corrected documents, because the README files, AGENTS.md, the skills and docs/*.md restate paths,
test names, launch arguments and PL_ settings that the code owns, and a move or a rename leaves the sentence behind.

A fact is a word of a code span (between backticks, or in a fenced block) that is one of four kinds:
  path          a repository path: its first folder is a folder of the repository (ios/Tools/check_archive.py), or a bare file name with a
                known extension (test_release.py). It must exist from the root or from the document's own folder (a Swift file may be named without .swift); a * matches by glob.
  test          a test class (BandUITests, Target/Class) or a test method (Class/testName, Class.testName, testName): it must be declared in a
                Swift file of a test folder or a test_*.py file. Swift Testing methods are checked only when the span names the class.
  launch        a -pl launch argument: it must be written in a file that is not a document.
  setting       a PL_ build or environment setting: it must be written in a file that is not a document.
A word with <, {, $, ~ or ... in it is a placeholder and is skipped. A document is only read; the tree of non-document files is what counts,
so one document never vouches for another. docs/PRD.md (a history of intent) and design-system/ are out of scope.
Findings the project had when this check was added are listed in .baseline-lint-known, per file, and may shrink but not grow.

  check_doc_facts.py   list the stale facts of the working copy
Stdlib only, so the gate needs nothing installed.
"""

import fnmatch
import glob
import os
import re
import subprocess
import sys

ROOT = subprocess.run(["git", "rev-parse", "--show-toplevel"], capture_output=True, text=True, check=True,
                      cwd=os.path.dirname(os.path.abspath(__file__))).stdout.strip()
SKIPPED_DOCS = {"docs/PRD.md"}
SKIPPED_FOLDERS = {".git", "node_modules", "DerivedData", ".build", "build", "design-system"}
FILE_EXTENSIONS = r"(?:py|sh|swift|json|plist|yml|yaml|xcconfig|xcstrings|js|entitlements|pbxproj|xcscheme|xctestplan)"
BARE_FILE = re.compile(rf"^[\w+-][\w.+-]*\.{FILE_EXTENSIONS}$")
PLACEHOLDER = re.compile(r"[<>{}$~]|\.\.\.|…")
TEST_CLASS = re.compile(r"^([A-Z]\w*Tests?)(?:[/.]([A-Za-z_]\w*))?(?:\(\))?$")
TEST_METHOD = re.compile(r"^(test[A-Z]\w*)(?:\(\))?$")
LAUNCH = re.compile(r"(?<![\w-])-pl[A-Z]\w*")
SETTING = re.compile(r"\bPL_[A-Z0-9]+(?:_[A-Z0-9]+)*")
TYPE_DECLARATION = re.compile(r"^[ \t]*(?:@\w+(?:\([^)]*\))?[ \t]+)*(?:(?:public|internal|final|private|fileprivate)[ \t]+)*"
                              r"(?:class|struct|enum|actor|extension)[ \t]+([A-Z]\w*)", re.M)
FUNCTION = re.compile(r"\bfunc[ \t]+([A-Za-z_]\w*)")
FENCE = re.compile(r"^(```|~~~).*?^\1[ \t]*$", re.M | re.S)
SPAN = re.compile(r"(`+)(?!`)(.+?)(?<!`)\1(?!`)", re.S)


def project_files(root):
    """Every file of the working copy that is not ignored, by path from its top."""
    try:
        out = subprocess.run(["git", "ls-files", "-z", "--cached", "--others", "--exclude-standard"], cwd=root, capture_output=True,
                             check=True).stdout.decode("utf-8")
        paths = [p for p in out.split("\0") if p and os.path.isfile(os.path.join(root, p))]
    except (subprocess.CalledProcessError, OSError):
        paths = []
    if not paths:
        for folder, folders, names in os.walk(root):
            folders[:] = [f for f in folders if f not in SKIPPED_FOLDERS]
            paths += [os.path.relpath(os.path.join(folder, n), root) for n in names]
    return sorted(p.replace(os.sep, "/") for p in paths if p.split("/")[0] not in SKIPPED_FOLDERS)


def read(root, path):
    try:
        with open(os.path.join(root, path), encoding="utf-8") as fh:
            return fh.read()
    except (UnicodeDecodeError, OSError):
        return ""


def documents(paths):
    """The documents read: the READMEs, AGENTS.md, the skills and docs/*.md, each by path."""
    found = []
    for p in paths:
        if p in SKIPPED_DOCS or not p.endswith(".md"):
            continue
        parts = p.split("/")
        if len(parts) == 1 or p == "ios/README.md" or (parts[0] == "docs" and len(parts) == 2) or (
                parts[0] == ".claude" and len(parts) == 4 and parts[1] == "skills" and parts[3] == "SKILL.md"):
            found.append(p)
    return found


class Tree:
    """What the working copy holds, read once: its paths, the test types and methods, the launch arguments and the PL_ settings."""

    def __init__(self, root):
        self.root = root
        self.paths = project_files(root)
        self.path_set = set(self.paths)
        self.folders = {p.split("/")[0] for p in self.paths if "/" in p}
        self.basenames = {p.rsplit("/", 1)[-1] for p in self.paths}
        self.directories = {p.rsplit("/", 1)[0] for p in self.paths if "/" in p}
        self.directories |= {d.rsplit("/", 1)[0] for d in list(self.directories) if "/" in d}
        self.directories |= {d.rsplit("/", 1)[0] for d in list(self.directories) if "/" in d}
        self.types = {}
        self.methods = set()
        self.launch = set()
        self.settings = set()
        for p in self.paths:
            if p.endswith(".md"):
                continue
            text = read(root, p)
            self.launch.update(LAUNCH.findall(text))
            self.settings.update(SETTING.findall(text))
            if p.endswith(".py") and p.rsplit("/", 1)[-1].startswith("test_"):
                funcs = set(re.findall(r"^[ \t]+def[ \t]+(test\w*)", text, re.M))
                self.methods |= funcs
                for name in re.findall(r"^class[ \t]+(\w+)", text, re.M):
                    self.types.setdefault(name, set()).update(funcs)
            if p.endswith(".swift") and "Tests" in p.split("/")[0:3].__str__():
                names = set(TYPE_DECLARATION.findall(text))
                funcs = set(FUNCTION.findall(text))
                self.methods |= funcs
                for name in names:
                    self.types.setdefault(name, set()).update(funcs)
        self.targets = {d for d in self.directories if d.endswith("Tests")}
        self.targets = {t.rsplit("/", 1)[-1] for t in self.targets}

    def has_path(self, doc, word):
        """Whether the word names a file or folder, from the root or from the folder of the document."""
        if "/" not in word and word in self.basenames:
            return True
        for base in ("", os.path.dirname(doc)):
            candidate = (base + "/" + word if base else word).rstrip("/")
            if candidate in self.path_set or candidate in self.directories or candidate + ".swift" in self.path_set:
                return True
            if "*" in candidate and any(fnmatch.fnmatch(p, candidate) for p in self.paths):
                return True
        return self.ignored(word)

    def ignored(self, word):
        """A path git ignores (a local settings file, a build folder) is not in the tree on purpose."""
        try:
            return subprocess.run(["git", "check-ignore", "-q", "--no-index", word], cwd=self.root, stderr=subprocess.DEVNULL).returncode == 0
        except OSError:
            return False


def words(span):
    """The words of a span, stripped of the punctuation a sentence puts around a path."""
    out = []
    for word in span.split():
        word = word.strip("()[],;'\"“”")
        word = re.sub(r"^-only-testing:", "", word).rstrip(".,:")
        if word:
            out.append(word)
    return out


def path_word(tree, doc, word):
    """The path a word names, or None when it is not a path: no line number, no anchor, no placeholder, not a URL or an absolute path."""
    if "://" in word or word.startswith(("/", "-", "@")) or PLACEHOLDER.search(word):
        return None
    word = re.sub(r"(?:#[\w-]*|:\d+(?:[-:]\d+)*)$", "", word)
    if "/" in word:
        first = word.split("/")[0]
        folder = os.path.dirname(doc)
        return word if first in tree.folders or (folder + "/" + first).lstrip("/") in tree.directories else None
    if BARE_FILE.match(word):
        return word
    return None


def check_span(tree, doc, span):
    """The stale facts of one span, each as (kind, text)."""
    bad = []
    for word in words(span):
        for match in LAUNCH.finditer(word):
            if match.group(0) not in tree.launch:
                bad.append(("launch argument", match.group(0)))
        for match in SETTING.finditer(word):
            if match.group(0) not in tree.settings:
                bad.append(("setting", match.group(0)))
        test = word
        parts = test.split("/")
        if parts[0] in tree.targets and len(parts) > 1:
            test = "/".join(parts[1:])
        found = TEST_CLASS.match(test)
        if found:
            name, method = found.group(1), found.group(2)
            if name in tree.targets and method is None:
                continue
            if name not in tree.types:
                bad.append(("test class", name))
            elif method and method not in tree.types[name] and method.startswith("test"):
                bad.append(("test method", f"{name}/{method}"))
            continue
        found = TEST_METHOD.match(word)
        if found:
            if found.group(1) not in tree.methods:
                bad.append(("test method", found.group(1)))
            continue
        path = path_word(tree, doc, word)
        if path and not tree.has_path(doc, path):
            bad.append(("path", path))
    return bad


def spans(text):
    """Every code span and fenced block of a document, each with its line number."""
    def blank_fence(match):
        return re.sub(r"[^\n]", " ", match.group(0))
    found = []
    for match in FENCE.finditer(text):
        body = match.group(0)
        found.append((text.count("\n", 0, match.start()) + 2, body.split("\n", 1)[-1].rsplit("\n", 1)[0]))
    rest = FENCE.sub(blank_fence, text)
    for match in SPAN.finditer(rest):
        found.append((rest.count("\n", 0, match.start()) + 1, match.group(2)))
    return found


def findings(root):
    tree = Tree(root)
    bad = []
    for doc in documents(tree.paths):
        seen = set()
        for number, span in spans(read(root, doc)):
            for line_offset, line in enumerate(span.split("\n")):
                for kind, text in check_span(tree, doc, line):
                    if (kind, text) in seen:
                        continue
                    seen.add((kind, text))
                    bad.append(f"{doc}:{number + line_offset}: {kind} `{text}` is not in the tree; fix the document, or point to where it lives")
    return bad


def main(root=ROOT, args=()):
    bad = findings(root)
    if bad:
        print("\n".join(bad))
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main(args=sys.argv[1:]))
