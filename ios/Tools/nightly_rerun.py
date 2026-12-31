"""The rerun of a failed full run (nightly_ui_tests.sh --rerun <commit> --fix <commit>...), docs/RELEASING.md "Rerun what failed".

  nightly_rerun.py plan <nightly folder> <repository> <failed commit> <out folder> <fix commit>...   writes rerun.json, or refuses
  nightly_rerun.py stages <rerun.json>              the stages the rerun needs, as --only names them
  nightly_rerun.py select <rerun.json> <stage>      that stage's -only-testing arguments
  nightly_rerun.py judge <rerun.json> <run folder>  prints the row that says whether every failed and changed test passed

The one rule: a commit counts as passed only when each of its tests passed on exactly its app code. So the rerun builds the failed
commit with nothing but test files and approved pictures changed, and every doubt refuses and asks for a whole run.

The Swift reading here is textual, not a compiler's. Where it cannot tell whether a declaration is used elsewhere, it treats it as
shared, which can only refuse more.
"""
import hashlib
import json
import os
import re
import subprocess
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from sanitizer_crash import FOUND as SANITIZER_CRASH, RESTART  # noqa: E402

UNIT, UI = "PraiseLineupTests", "PraiseLineupUITests"
TEST_FILE = re.compile(rf"^ios/({UNIT}|{UI})/(?!Support/).*\.swift$")
PICTURE = re.compile(r"^ios/ShotBaselines/(iphone|ipad)-[^/]+/([a-z]+)-[^/]+\.png$")
HARNESS = re.compile(r'harness:\s*"([a-z]+)"')
# Documents: the fix's changes to them are left out of what the rerun builds, except to one a test reads (PrivacyPolicyTests).
DOCUMENT = re.compile(r"^(docs/|[^/]+\.md$|ios/README\.md$)")
READ_BY_TESTS = ("docs/PRIVACY-POLICY.md",)
FULL_COMMIT = re.compile(r"^[0-9a-f]{40}$")
AGAIN = "run the whole run instead: sh ios/Tools/nightly_ui_tests.sh --again"
# xcodebuild's status when tests failed and nothing else did.
TESTS_FAILED = 65
# Results a full run counts as fine beside "Passed".
EXCUSABLE = ("Skipped", "Expected Failure")

PHONE_ROW, IPAD_ROW = "UI suites, iPhone 18 Pro", "UI suites, iPad Pro 11-inch"
LIVE_ROW = "Live sync tests, iPhone 18 Pro"
TSAN_ROW = "App unit tests, Thread Sanitizer"
CHART_ROW = "Chart fit on every song, no sanitizer"
# The one test of the stage above. Under the Thread Sanitizer it takes only a sample of the songs, so a pass there is no pass on
# every song. nightly_ui_tests.sh names it too, and test_nightly_rerun_run.py checks that they agree.
CHART_TEST = ("ChartFitTests", "testAutoNeverNeedsMorePagesThanOneColumnAndNeverBreaksAWordOnEveryMeasuredScreen")
UNIT_STAGES = ("tsan", "live", "chart")
PHASE_ROW = re.compile(r"^Two-person phase ([A-E]), ")
PHASES_NOT_RUN = "Two-person phases C and D"
# The rows a finished full run always has. A run without one of them did not try all of its tests.
WHOLE_RUN = ("Live sync tests", "Two-person phase A", "Two-person phase B", "Two-person phase E", "Speed:", "Release archive", "Random orders",
             "Pretend server against the real one", TSAN_ROW, CHART_ROW, "Server tests, Thread Sanitizer", PHONE_ROW, IPAD_ROW)


class Refused(Exception):
    pass


# --- Reading Swift ---

SWIFT_PIECE = re.compile(r'//[^\n]*|/\*|(#*)(""")|(#*)(")|.', re.S)


def swift_pieces(text):
    """(kind, text) for code, comment and string pieces of a Swift file."""
    i, n = 0, len(text)
    while i < n:
        m = SWIFT_PIECE.match(text, i)
        if m.group().startswith("//"):
            yield "comment", m.group()
            i = m.end()
        elif m.group() == "/*":
            depth, j = 1, i + 2
            while j < n and depth:
                if text.startswith("/*", j):
                    depth, j = depth + 1, j + 2
                elif text.startswith("*/", j):
                    depth, j = depth - 1, j + 2
                else:
                    j += 1
            yield "comment", text[i:j]
            i = j
        elif m.group(2) or m.group(4):
            j = string_end(text, m)
            yield "string", text[i:j]
            i = j
        else:
            yield "code", m.group()
            i = m.end()


def string_end(text, opening):
    """Where the string literal that `opening` starts ends. An interpolation may hold strings of its own, whose quotes are not
    the outer string's end."""
    hashes, quote = (opening.group(1), '"""') if opening.group(2) else (opening.group(3), '"')
    close, escape, j, n = quote + hashes, "\\" + hashes, opening.end(), len(text)
    while j < n and not text.startswith(close, j):
        if text.startswith(escape + "(", j):
            depth, j = 1, j + len(escape) + 1
            while j < n and depth:
                inner = SWIFT_PIECE.match(text, j)
                if inner.group(2) or inner.group(4):
                    j = string_end(text, inner)
                else:
                    depth += {"(": 1, ")": -1}.get(inner.group(), 0)
                    j = inner.end()
        else:
            j += len(escape) + 1 if text.startswith(escape, j) else 1
    return min(j + len(close), n)


def without_comments(text):
    return "".join(" " if kind == "comment" else piece for kind, piece in swift_pieces(text))


def masked(text):
    """The file with comments and string contents blanked, at the same length, so braces and names are only the code's."""
    return "".join(piece if kind == "code" else re.sub(r"[^\n]", " ", piece) for kind, piece in swift_pieces(text))


def normalized(text):
    """The code with comments gone and its spacing and blank lines evened out. A string literal is kept as written, since its
    spaces and line breaks are what a test reads."""
    parts, code = [], []

    def flush():
        parts.append(re.sub(r" ?\n[ \n]*", "\n", re.sub(r"[^\S\n]+", " ", "".join(code))))
        code.clear()

    for kind, piece in swift_pieces(text):
        if kind == "string":
            flush()
            parts.append(piece)
        else:
            code.append(" " if kind == "comment" else piece)
    flush()
    return "".join(parts).strip()


def interpolated(string):
    """The code a string literal interpolates."""
    opening = "\\" + "#" * (len(string) - len(string.lstrip("#"))) + "("
    start = string.find(opening)
    while start >= 0:
        end, depth = start + len(opening), 1
        while end < len(string) and depth:
            depth += {"(": 1, ")": -1}.get(string[end], 0)
            end += 1
        yield string[start + len(opening):end - 1]
        start = string.find(opening, end)


def names_used(text):
    """The names a file's code writes, those inside a string's interpolation too."""
    inside = [code for kind, piece in swift_pieces(text) if kind == "string" for code in interpolated(piece)]
    return set(re.findall(r"[A-Za-z_]\w*", " ".join([masked(text), *inside])))


TOKEN = re.compile(r"`[^`\n]+`|@?[A-Za-z_]\w*|[{}()\n;:,.<>=]|[^\sA-Za-z_`{}()\n;:,.<>=@]+|@")
TYPE_WORDS = {"class", "struct", "enum", "actor", "extension", "protocol"}
MEMBER_WORDS = {"func", "var", "let", "typealias", "subscript", "init", "deinit", "case", "associatedtype"}


class Decl:
    def __init__(self, kind, name, owner, private, override, test, start):
        self.kind, self.name, self.owner = kind, name, owner  # owner: the enclosing types, outermost first
        self.private, self.override, self.test = private, override, test
        self.start, self.end = start, start
        self.inherits = []
        self.several = False  # one let or var that declares more names than the first


# A comma outside every bracket and then another name with its type or value.
NEXT_NAME = re.compile(r",\s*`?[A-Za-z_]\w*`?\s*[:=]")


def declares_several(code, start):
    """Whether the let or var statement that goes on at `start` of the masked code declares a second name."""
    depth = 0
    for i in range(start, len(code)):
        char = code[i]
        depth += 1 if char in "([{" else -1 if char in ")]}" else 0
        if depth < 0 or depth == 0 and char == ";":
            return False
        if depth == 0 and char == "," and NEXT_NAME.match(code, i):
            return True
        if depth == 0 and char == "\n" and not code[:i].rstrip().endswith(",") and not code[i:].lstrip().startswith(","):
            return False
    return False


def declarations(text):
    """The top-level and member declarations of a Swift file, with the span of each in the masked text."""
    code = masked(text)
    tokens = [(m.group(), m.start(), m.end()) for m in TOKEN.finditer(code)]
    found, stack = [], []  # stack: the Decl each open brace belongs to, or None for any other brace
    pending, opening, i = [], None, 0

    def skip_parens(j):
        depth = 0
        while j < len(tokens):
            depth += {"(": 1, ")": -1}.get(tokens[j][0], 0)
            j += 1
            if not depth:
                break
        return j

    while i < len(tokens):
        word, start, end = tokens[i]
        at_member = all(d is not None and d.kind in TYPE_WORDS for d in stack)
        following = tokens[i + 1][0] if i + 1 < len(tokens) else ""
        if word == "{":
            stack.append(opening)
            opening, pending = None, []
        elif word == "}":
            closed = stack.pop() if stack else None
            if closed is not None:
                closed.end = end
            opening, pending = None, []
        elif word.startswith("@") or word in ("private", "fileprivate", "override"):
            pending.append((word, start))
            if following == "(":
                if word in ("private", "fileprivate"):
                    pending.pop()  # private(set) is still read from other files
                i = skip_parens(i + 1)
                continue
        elif at_member and (word in MEMBER_WORDS or word in TYPE_WORDS and following not in MEMBER_WORDS):
            name = following.strip("`") if word not in ("init", "deinit", "subscript") else word
            owner = tuple(d.name for d in stack)
            words = [w for w, _ in pending]
            private = "private" in words or "fileprivate" in words or any(d.private for d in stack)
            decl = Decl(word, name, owner, private, "override" in words, "@Test" in words,
                        pending[0][1] if pending else start)
            found.append(decl)
            pending = []
            j = i + 2
            if word in TYPE_WORDS:
                while tokens[j][0] == ".":  # extension Outer.Inner
                    decl.name, j = tokens[j + 1][0], j + 2
                seen_colon = False
                while j < len(tokens) and tokens[j][0] != "{":
                    seen_colon = seen_colon or tokens[j][0] == ":"
                    if tokens[j][0] == "where":
                        break
                    if seen_colon and re.match(r"[A-Za-z_]", tokens[j][0]):
                        decl.inherits.append(tokens[j][0])
                    j += 1
                opening = decl
            elif word in ("func", "init", "subscript", "deinit"):
                # The body's brace is the first one outside the parameters; a protocol requirement has none.
                j = i + 1
                while j < len(tokens) and tokens[j][0] not in ("{", "}"):
                    j = skip_parens(j) if tokens[j][0] == "(" else j + 1
                if j < len(tokens) and tokens[j][0] == "{":
                    opening = decl
                    i = j
                    continue
            else:
                opening = decl if "{" in code[end:code.find("\n", end) + 1] else None
                decl.end = code.find("\n", end) + 1 or len(code)
                decl.several = word in ("let", "var") and declares_several(code, end)
        elif word not in ("\n", "public", "internal", "open", "final", "static", "class", "nonisolated", "mutating", "lazy",
                          "weak", "convenience", "required", "indirect", "dynamic", "unowned", "async", "@"):
            pending = []
        i += 1
    for decl in stack:
        if decl is not None:
            decl.end = len(code)
    return found


class Tests:
    """The tests and helpers of the two test targets in one tree: a mapping of path to text."""

    def __init__(self, files):
        self.files = {path: text for path, text in files.items() if path.endswith(".swift")
                      and path.startswith((f"ios/{UNIT}/", f"ios/{UI}/"))}
        self.decls = {path: declarations(text) for path, text in self.files.items()}
        self.words = {path: names_used(text) for path, text in self.files.items()}
        parents = {}
        for decls in self.decls.values():
            for d in decls:
                if d.kind == "class":
                    parents.setdefault(d.name, set()).update(d.inherits)
        self.xctest = {"XCTestCase"}
        while True:
            more = {name for name, inherits in parents.items() if inherits & self.xctest} - self.xctest
            if not more:
                break
            self.xctest |= more
        self.tests = {path: [d for d in decls if self.is_test(d)] for path, decls in self.decls.items()}
        self.suites = {suite(d) for tests in self.tests.values() for d in tests if d.owner}

    def is_test(self, d):
        return d.kind == "func" and (d.test or bool(d.owner) and d.owner[-1] in self.xctest and d.name.startswith("test"))

    def shares(self, path):
        """Whether another test file may use something this file declares."""
        others = {p: words for p, words in self.words.items() if p != path}
        for d in self.decls.get(path, []):
            if d.private or d in self.tests[path]:
                continue
            in_suite = "/".join(d.owner) in self.suites
            # A suite another file names may have tests there, in an extension or a subclass, that run its set-up too.
            named = bool(d.owner) and any(d.owner[-1] in words for words in others.values())
            if d.kind in TYPE_WORDS:
                if d.kind == "extension":
                    if d.inherits and d.name not in self.suites:
                        return True  # a conformance takes effect without its name being written
                    continue
                if "/".join((*d.owner, d.name)) in self.suites:
                    # A subclass takes its set-up, and so do the tests another file adds to it in an extension.
                    if any(d.name in other.inherits or other.kind == "extension" and other.name == d.name
                           for p, decls in self.decls.items() if p != path for other in decls):
                        return True
                    continue
            elif d.override:
                if not in_suite or named:
                    return True
                continue
            elif d.several or d.kind == "subscript" or not re.match(r"[A-Za-z_]", d.name):
                return True  # used without its name being written, or under a second name that is not looked for
            elif d.kind in ("init", "deinit", "case"):
                # Reached through its type's name, which is looked for only when the type is this file's own.
                own = any(t.kind in TYPE_WORDS - {"extension"} and d.owner and t.name == d.owner[-1] for t in self.decls[path])
                if not own or in_suite and named:
                    return True
                continue
            if any(d.name in words and (not in_suite or d.owner[-1] in words) for words in others.values()):
                return True
        return False

    def inherited(self, path):
        """Whether a class inherits tests this file declares, so that they run under another suite's name too."""
        bases = {d.owner[-1] for d in self.tests.get(path, []) if d.owner}
        return any(bases.intersection(d.inherits) for decls in self.decls.values() for d in decls if d.kind == "class")

    def code(self, path):
        return normalized(self.files.get(path, ""))

    def test_code(self, path, suite_name, name):
        text = self.files.get(path, "")
        return "\n".join(normalized(text[d.start:d.end]) for d in self.tests.get(path, []) if suite(d) == suite_name and d.name == name)

    def outside_tests(self, path):
        """The file's code with its tests cut out: what another file could lean on."""
        text = self.files.get(path, "")
        for d in sorted(self.tests.get(path, []), key=lambda d: d.start, reverse=True):
            text = text[:d.start] + text[d.end:]
        return normalized(text)


def suite(d):
    return "/".join(d.owner)


# --- What the fix may change ---

def refusal_for(path):
    if path in READ_BY_TESTS:
        return f"the fix changes a document a test reads ({path})"
    if path.startswith("ios/Packages/"):
        return f"the fix changes a package ({path})"
    if ".xcodeproj/" in path or re.match(r"^ios/(Config/|[^/]+\.(plist|entitlements)$)", path):
        return f"the fix changes a project file ({path})"
    if path.startswith(("ios/Tools/", ".github/", ".githooks/", "scripts/")):
        return f"the fix changes the run's own scripts ({path})"
    if path.startswith(f"ios/{UNIT}/Support/") or path.startswith(f"ios/{UI}/Support/"):
        return f"the fix changes a shared test helper ({path})"
    if re.match(r"^ios/(PraiseLineup(Widget|Notifications|Share)?|Shared)/", path):
        return f"the fix changes app code ({path})"
    return f"the fix changes a file that is neither a test file nor an approved picture ({path})"


def check_changes(before, after, changed):
    """What the changed paths ask to run, or Refused. `before` and `after` map path to text for the test targets' Swift files of the
    failed commit and of what the rerun builds; `changed` maps each differing path to "A", "M" or "D"."""
    old, new = Tests(before), Tests(after)
    files, pictures = [], []
    for path, status in sorted(changed.items()):
        picture = PICTURE.match(path)
        if picture:
            pictures.append((picture.group(1), picture.group(2), path))
        elif TEST_FILE.match(path):
            if status == "D":
                raise Refused(f"the fix deletes a test file ({path})")
            if not new.tests.get(path):
                raise Refused(f"the fix changes a shared test helper ({path} holds no test of its own)")
            if (old.shares(path) or new.shares(path)) and old.outside_tests(path) != new.outside_tests(path):
                raise Refused(f"the fix changes a shared test helper ({path} declares what other test files use)")
            if (old.inherited(path) or new.inherited(path)) and old.code(path) != new.code(path):
                raise Refused(f"the fix changes a shared test helper ({path} holds tests another suite inherits)")
            if declaring(old, UNIT, *CHART_TEST) == [path] and not declaring(new, UNIT, *CHART_TEST):
                raise Refused(f"the fix renames or removes the test that fits every song ({path}), which the run asks for by name")
            files.append(path)
        else:
            raise Refused(refusal_for(path))
    return old, new, files, pictures


def harness_tests(tests, harness):
    found = [d for path, text in tests.files.items() if harness in HARNESS.findall(without_comments(text)) for d in tests.tests[path]]
    if not found:
        raise Refused(f"no test is known to compare the approved pictures that start with {harness}-")
    return found


def stages_of(path, d):
    """The stages of a full run that run this test."""
    if path.startswith(f"ios/{UNIT}/"):
        if (suite(d), d.name) == CHART_TEST:
            return ["tsan", "chart"]
        return ["tsan", "live"] if suite(d) == "SyncLiveTests" else ["tsan"]
    if suite(d) == "TwoDeviceJourney":
        return ["journey"]
    if suite(d) == "PerformanceUITests":
        return ["speed"]
    return ["iphone", "ipad"]


def declaring(tests, target, suite_name, name):
    return sorted(path for path, found in tests.tests.items() if path.startswith(f"ios/{target}/")
                  and any(suite(d) == suite_name and d.name == name for d in found))


def fingerprint(tests, pictures, stage, target, suite_name, name):
    """What the fix can change about one test: its own declaration, the code outside the tests of the file that declares it, and
    the approved pictures it compares with on that stage's device. A test that failed is run again only when this differs from
    what it last failed with, so a fix to its neighbor in the same file is no fix to it."""
    parts = [f"{p}\n{tests.outside_tests(p)}\n{tests.test_code(p, suite_name, name)}"
             for p in declaring(tests, target, suite_name, name)]
    harnesses = {h for part in parts for h in HARNESS.findall(part)}
    parts += [f"{path} {blob}" for path, blob in sorted(pictures.items())
              if (m := PICTURE.match(path)) and m.group(1) == stage and m.group(2) in harnesses]
    return hashlib.sha256("\n".join(parts).encode()).hexdigest()


def base_name(identifier):
    """("Suite", "name") of an id xcresult gives, such as Suite/name() or Suite/name(argument:)."""
    head = identifier.split("(", 1)[0].split("/")
    return "/".join(head[:-1]), head[-1]


def plan_tests(before, after, changed, failed, earlier=(), before_pictures=None, after_pictures=None):
    """The tests to run, or Refused.

    failed: (stage, test id) of each test the full run failed. earlier: (stage, test id, fingerprint) of each test an earlier rerun
    of that run failed. before_pictures, after_pictures: path to blob id of each approved picture in the two trees."""
    before_pictures, after_pictures = before_pictures or {}, after_pictures or {}
    old, new, files, pictures = check_changes(before, after, changed)
    required = {}

    def need(stage, path, d, why):
        target = UNIT if path.startswith(f"ios/{UNIT}/") else UI
        key = (stage, target, suite(d), d.name)
        if required.get(key, {}).get("why") != "failed":
            required[key] = {"stage": stage, "target": target, "suite": suite(d), "name": d.name, "why": why,
                             "xctest": not d.test}

    for path in files:
        for d in new.tests[path]:
            for stage in stages_of(path, d):
                need(stage, path, d, "changed")
    for device, harness, _ in pictures:
        for d in harness_tests(new, harness):
            for path in declaring(new, UI, suite(d), d.name):
                need(device, path, d, "changed")
    for stage, identifier in failed:
        target = UNIT if stage in UNIT_STAGES else UI
        suite_name, name = base_name(identifier)
        paths = declaring(new, target, suite_name, name)
        if not declaring(old, target, suite_name, name):
            raise Refused(f"the full run's failure {identifier} is no test this commit declares")
        if not paths:
            raise Refused(f"the failed test {identifier} is gone from the fix's test files")
        d = next(d for d in new.tests[paths[0]] if suite(d) == suite_name and d.name == name)
        need(stage, paths[0], d, "failed")
    failed_with = [(stage, identifier, fingerprint(old, before_pictures, stage, UNIT if stage in UNIT_STAGES else UI,
                                                   *base_name(identifier))) for stage, identifier in failed] + list(earlier)
    prints = {}
    for key, test in required.items():
        prints[key] = fingerprint(new, after_pictures, *key)
        for stage, identifier, was in failed_with:
            if stage == test["stage"] and base_name(identifier) == (test["suite"], test["name"]) and was == prints[key]:
                raise Refused(f"the failed test {identifier} has no fix: its code and pictures are as when it failed, "
                              "and nothing is retried")
    if not required:
        raise Refused("the fix changes no test file and no approved picture")
    return [dict(test, fingerprint=prints[key]) for key, test in sorted(required.items())]


def selections(required):
    """stage to the -only-testing values that run at least the required tests."""
    chosen = {}
    for test in required:
        ids = chosen.setdefault(test["stage"], set())
        if test["stage"] == "chart":  # the stage runs this one test, never its suite
            ids.add(f"{test['target']}/{test['suite']}/{test['name']}")
            continue
        # A Swift Testing test's id holds its argument labels, which are not read here, so its whole suite runs.
        if test["suite"] and test["why"] == "failed" and test["xctest"]:
            ids.add(f"{test['target']}/{test['suite']}/{test['name']}")
        elif test["suite"]:
            ids.add(f"{test['target']}/{test['suite']}")
        else:
            ids.add(test["target"])
    return {stage: sorted(i for i in ids if not any(i.startswith(other + "/") for other in ids)) for stage, ids in chosen.items()}


def accepted(test, excused):
    """The results a required test passes a rerun with. The next rerun counts any other one as a failure."""
    key = (test["stage"], test["suite"], test["name"])
    return {"Passed"} | ({result for result in EXCUSABLE if (*key, result) in excused} if test["why"] == "changed" else set())


def judge(required, results, excused):
    """The required tests that did not pass. results: stage to (test id, result) pairs of the rerun; excused: the (stage, suite,
    name, result) of each test the full run skipped or saw fail as it expects."""
    excused = {tuple(e) for e in excused}
    seen = {}
    for stage, pairs in results.items():
        for identifier, result in pairs:
            seen.setdefault((stage, *base_name(identifier)), []).append(result)
    bad = []
    for test in required:
        key = (test["stage"], test["suite"], test["name"])
        got = seen.get(key, [])
        if not got or set(got) - accepted(test, excused):
            bad.append(f"{test['stage']} {test['suite']}/{test['name']}: {', '.join(sorted(set(got))) or 'did not run'}")
    return bad


# --- The full run's folder ---

def xcresult(path, what):
    out = subprocess.run(["xcrun", "xcresulttool", "get", "test-results", what, "--path", path, "--compact"],
                         capture_output=True, text=True)
    if out.returncode != 0 or not out.stdout.strip():
        raise Refused(f"the result bundle {os.path.basename(path)} cannot be read")
    return json.loads(out.stdout)


def test_results(path):
    """(test id, result) of each test in a result bundle."""
    found, nodes = [], list(xcresult(path, "tests").get("testNodes", []))
    while nodes:
        node = nodes.pop()
        if node.get("nodeType") == "Test Case":
            found.append((node.get("nodeIdentifier", ""), node.get("result", "")))
        else:
            nodes += node.get("children", [])
    return found


def bundles(run):
    """(stage, result bundle, log) of each test run a full run or a rerun may have made."""
    named = [("iphone", "ui-iphone"), ("iphone", "ui-iphone-server"), ("ipad", "ui-ipad"), ("ipad", "ui-ipad-server"),
             ("live", "live-sync"), ("tsan", "tsan-app"), ("chart", "chart-fit"), ("speed", "speed"), ("speed", "speed-tabs")]
    named += [("journey", f"journey/{phase}") for phase in "ABCDE"]
    return [(stage, os.path.join(run, name + ".xcresult"), os.path.join(run, name + ".log"))
            for stage, name in named if os.path.isdir(os.path.join(run, name + ".xcresult"))]


def row_bundle(name):
    """(stage, result bundle's name) of a row that can name its failed tests; None for any other row."""
    for row, stage, bundle in ((PHONE_ROW, "iphone", "ui-iphone"), (IPAD_ROW, "ipad", "ui-ipad")):
        if name == row:
            return stage, bundle
        if name == row + ", local server suites":
            return stage, bundle + "-server"
    if name == LIVE_ROW:
        return "live", "live-sync"
    if name == TSAN_ROW:
        return "tsan", "tsan-app"
    if name == CHART_ROW:
        return "chart", "chart-fit"
    phase = PHASE_ROW.match(name)
    return ("journey", f"journey/{phase.group(1)}") if phase else None


def read_lines(path):
    if not os.path.isfile(path):
        return []
    with open(path, errors="replace") as f:
        return f.read().splitlines()


def first_run_failures(rows, exits, summaries):
    """(stage, test id) of each test a finished full run failed, or Refused when a stage failed for anything a test does not name.

    rows: the run's stages.tsv rows; exits: row name to xcodebuild's exit status; summaries: row name to (the result bundle's
    summary, its log's lines)."""
    if not rows:
        raise Refused("the full run recorded no stage")
    for needed in WHOLE_RUN:
        if not any(r[0].startswith(needed) for r in rows):
            raise Refused(f"the full run has no row for {needed.rstrip(':')}, so it did not try all of its tests")
    names = {r[0].split(",")[0] for r in rows}
    if PHASES_NOT_RUN not in names and not {"Two-person phase C", "Two-person phase D"} <= names:
        raise Refused("the full run has no row for the two-person phases C and D, so it did not try all of its tests")
    failed = []
    for name, status, *_ in (r for r in rows if r[1] != "passed"):
        if name == PHASES_NOT_RUN and status == "not run":
            continue
        where = row_bundle(name)
        if status != "failed" or not where or name not in summaries:
            raise Refused(f"the stage \"{name}\" failed without naming a test")
        summary, log = summaries[name]
        log = "\n".join(log).split(SANITIZER_CRASH)[-1]
        if exits.get(name) != TESTS_FAILED:
            raise Refused(f"the stage \"{name}\" did not end as a run with only failed tests ends (exit {exits.get(name)})")
        if RESTART in log:
            raise Refused(f"a test process died in the stage \"{name}\", so what it took with it cannot be told")
        if where[0] == "tsan" and "ThreadSanitizer:" in log:
            raise Refused(f"the stage \"{name}\" reported a race, which names no test")
        named = [f.get("testIdentifierString", "") for f in summary.get("testFailures", [])]
        if not named or not all(named) or summary.get("failedTests", 0) > len(named):
            raise Refused(f"the stage \"{name}\" failed without naming a test")
        failed += [(where[0], identifier) for identifier in named]
    phases_skipped = any(r[0] == PHASES_NOT_RUN and r[1] != "passed" for r in rows)
    if phases_skipped and not any(stage == "journey" for stage, _ in failed):
        raise Refused(f"\"{PHASES_NOT_RUN}\" did not run and no phase names why")
    return sorted(set(failed))


def read_first_run(run):
    """(failed, excused) of a finished full run's folder."""
    if not os.path.isfile(os.path.join(run, "complete")):
        raise Refused(f"the full run in {os.path.basename(run)} was cut short, or is from before a run could be rerun")
    rows = [line.split("\t") for line in read_lines(os.path.join(run, "stages.tsv")) if line.strip()]
    exits = {name: int(status) for name, status in (line.split("\t") for line in read_lines(os.path.join(run, "exits.tsv")))}
    summaries = {}
    for row in rows:
        where = row_bundle(row[0])
        if row[1] == "failed" and where:
            path = os.path.join(run, where[1] + ".xcresult")
            if os.path.isdir(path):
                summaries[row[0]] = (xcresult(path, "summary"), read_lines(os.path.join(run, where[1] + ".log")))
    failed = first_run_failures(rows, exits, summaries)
    excused = set()
    for stage, path, _ in bundles(run):
        excused |= {(stage, *base_name(i), result) for i, result in test_results(path) if result in EXCUSABLE}
    return failed, sorted(excused)


def run_results(home):
    """(run folder's name, the words of its result file) of each run that has one, oldest first."""
    runs = os.path.join(home, "runs")
    found = []
    for name in sorted(os.listdir(runs)) if os.path.isdir(runs) else []:
        words = " ".join(read_lines(os.path.join(runs, name, "result"))).split()
        if words:
            found.append((name, words))
    return found


def base_run(home, commit):
    """The name of the newest full run that failed this commit."""
    mine = [(name, words) for name, words in run_results(home) if words[1:2] == [commit]]
    if any(words[0] == "passed" for _, words in mine):
        raise Refused(f"{commit[:8]} has passed already")
    if not mine:
        raise Refused(f"no full run on this Mac failed {commit[:8]} (a run cut off before its result leaves none)")
    return mine[-1][0]


def earlier_failures(home, first):
    """(stage, test id, fingerprint) of each test an earlier rerun of this full run failed, read from its result bundles, so a
    rerun that was stopped before its end counts too."""
    found = []
    runs = os.path.join(home, "runs")
    for name in sorted(os.listdir(runs)):
        try:
            with open(os.path.join(runs, name, "rerun.json")) as f:
                earlier = json.load(f)
        except (OSError, ValueError):
            continue
        if earlier.get("first") != first:
            continue
        excused = {tuple(e) for e in earlier["excused"]}
        asked = {(t["stage"], t["suite"], t["name"]): t for t in earlier["required"]}
        for stage, path, _ in bundles(os.path.join(runs, name)):
            for identifier, result in test_results(path):
                key = (stage, *base_name(identifier))
                if key in asked and result not in accepted(asked[key], excused):
                    found.append((stage, identifier, asked[key]["fingerprint"]))
    return found


# --- git ---

def git(repo, *args, env=None, raw=False):
    out = subprocess.run(["git", "-C", repo, *args], capture_output=True, env=env)
    if out.returncode != 0:
        raise Refused(f"git {args[0]} failed: {out.stderr.decode(errors='replace').strip()}")
    return out.stdout if raw else out.stdout.decode().strip()


def resolve(repo, name):
    out = subprocess.run(["git", "-C", repo, "rev-parse", "--verify", "--quiet", f"{name}^{{commit}}"], capture_output=True, text=True)
    if out.returncode != 0:
        raise Refused(f"{name} is not a commit of this repository (fetch origin first)")
    return out.stdout.strip()


def ancestor(repo, commit, of):
    return subprocess.run(["git", "-C", repo, "merge-base", "--is-ancestor", commit, of], capture_output=True).returncode == 0


def entry(repo, tree, path):
    """(mode, blob) of a path in a tree, or None."""
    out = git(repo, "ls-tree", tree, "--", path)
    if not out:
        return None
    mode, _, blob = out.split("\t")[0].split()
    return mode, blob


def diff(repo, a, b):
    out = git(repo, "diff-tree", "-r", "-z", "--no-renames", "--name-status", a, b, raw=True).decode().split("\0")
    return {path: status for status, path in zip(out[::2], out[1::2])}


def apply_fixes(repo, commit, fixes, scratch):
    """A commit holding the failed commit with each fix's own changes to it, in main's order, and nothing else."""
    index = os.path.join(scratch, "rerun-index")
    env = dict(os.environ, GIT_INDEX_FILE=index, GIT_AUTHOR_NAME="Full run", GIT_AUTHOR_EMAIL="full-run@localhost",
               GIT_COMMITTER_NAME="Full run", GIT_COMMITTER_EMAIL="full-run@localhost")
    git(repo, "read-tree", commit, env=env)
    for fix in fixes:
        for path, status in diff(repo, f"{fix}^", fix).items():
            if DOCUMENT.match(path) and path not in READ_BY_TESTS:
                continue
            if not (TEST_FILE.match(path) or PICTURE.match(path)):
                raise Refused(refusal_for(path))
            now = git(repo, "ls-files", "-s", "--", path, env=env).split()
            now = (now[0], now[1]) if now else None
            was, will = entry(repo, f"{fix}^", path), entry(repo, fix, path)
            if now != was and now != will and not PICTURE.match(path):
                # Main changed this file between the failed commit and the fix: only the fix's own lines are taken.
                if not (now and was and will):
                    raise Refused(f"{path} differs between the failed commit and the fix in more than the fix's own lines")
                names = []
                for label, (_, blob) in (("ours", now), ("base", was), ("theirs", will)):
                    names.append(os.path.join(scratch, f"rerun-{label}"))
                    with open(names[-1], "wb") as f:
                        f.write(git(repo, "cat-file", "blob", blob, raw=True))
                if subprocess.run(["git", "merge-file", "-q", *names], capture_output=True).returncode != 0:
                    raise Refused(f"the fix's change to {path} does not apply to the failed commit")
                will = (will[0], git(repo, "hash-object", "-w", names[0]))
            if will:
                git(repo, "update-index", "--add", "--cacheinfo", f"{will[0]},{will[1]},{path}", env=env)
            else:
                git(repo, "update-index", "--force-remove", "--", path, env=env)
    tree = git(repo, "write-tree", env=env)
    return git(repo, "commit-tree", tree, "-p", commit, "-m", f"Rerun of {commit[:8]}", env=env)


def tree_files(repo, commit):
    """(the test targets' Swift files as path to text, the approved pictures as path to blob) of a commit."""
    listing = git(repo, "ls-tree", "-r", "-z", commit, "--", f"ios/{UNIT}", f"ios/{UI}", "ios/ShotBaselines", raw=True).decode()
    texts, pictures = {}, {}
    for line in filter(None, listing.split("\0")):
        info, path = line.split("\t", 1)
        if path.endswith(".swift"):
            texts[path] = git(repo, "cat-file", "blob", info.split()[2], raw=True).decode(errors="replace")
        elif PICTURE.match(path):
            pictures[path] = info.split()[2]
    return texts, pictures


def plan(home, repo, commit, out, fixes):
    commit = resolve(repo, commit)
    if not fixes:
        raise Refused("no fix was named (--fix <commit on main>)")
    fixes = [resolve(repo, f) for f in fixes]
    for fix in fixes:
        if not ancestor(repo, fix, "origin/main"):
            raise Refused(f"the fix {fix[:8]} is not on origin/main")
        if ancestor(repo, fix, commit):
            raise Refused(f"the fix {fix[:8]} is in {commit[:8]} already")
        if len(git(repo, "rev-list", "--parents", "-n", "1", fix).split()) != 2:
            raise Refused(f"the fix {fix[:8]} is not a commit with one parent")
    order = git(repo, "rev-list", "--reverse", "--topo-order", "origin/main").split()
    fixes = sorted(set(fixes), key=order.index)
    first = base_run(home, commit)
    run = os.path.join(home, "runs", first)
    failed, excused = read_first_run(run)
    built = apply_fixes(repo, commit, fixes, out)
    changed = diff(repo, commit, built)
    before, before_pictures = tree_files(repo, commit)
    after, after_pictures = tree_files(repo, built)
    required = plan_tests(before, after, changed, failed, earlier_failures(home, first), before_pictures, after_pictures)
    backend = " ".join(read_lines(os.path.join(run, "backend"))).strip()
    if not FULL_COMMIT.match(backend):
        raise Refused("the full run does not say which backend it tested against")
    return {"commit": commit, "first": first, "fixes": fixes, "built": built, "backend": backend, "changed": sorted(changed),
            "failed": failed, "excused": excused, "required": required}


def main(argv):
    cmd, args = argv[0], argv[1:]
    if cmd == "plan":
        home, repo, commit, out, *fixes = args
        try:
            made = plan(home, repo, commit, out, fixes)
        except Refused as e:
            print(f"No rerun: {e}. Nothing was run; {AGAIN}", file=sys.stderr)
            return 4
        with open(os.path.join(out, "rerun.json"), "w") as f:
            json.dump(made, f, indent=1)
        for key in ("commit", "first", "built", "backend"):
            print(f"{key}={made[key]}")
        return 0
    with open(args[0]) as f:
        made = json.load(f)
    if cmd == "stages":
        names = {"iphone": "phones", "chart": "tsan"}
        print(" ".join(sorted({names.get(s, s) for s in selections(made["required"])})))
    elif cmd == "select":
        print(" ".join(f"-only-testing:{i}" for i in selections(made["required"]).get(args[1], [])))
    elif cmd == "judge":
        results = {}
        try:
            for stage, path, _ in bundles(args[1]):
                results.setdefault(stage, []).extend(test_results(path))
            bad = judge(made["required"], results, made["excused"])
        except Refused as e:
            bad = [str(e)]
        total = len(made["required"])
        detail = " | ".join(bad[:8]) + (f" | and {len(bad) - 8} more" if len(bad) > 8 else "")
        print("\t".join(["Rerun: every failed and changed test", "failed" if bad else "passed", str(total - len(bad)),
                         str(len(bad)), "0", detail]))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
