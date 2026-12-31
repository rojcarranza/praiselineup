#!/usr/bin/env python3
"""Tests for nightly_rerun.py, which decides what the rerun of a failed full run may be and whether it passed.

Intent (issue #1380; the need: "Only the failed and changed tests, on the same app code"): no commit counts as passed unless each
of its tests passed on exactly its app code. So a rerun is refused when the fix changes app code, a package, a project file, a
shared test helper or the run's own scripts, when the full run was cut short or a stage failed without naming a test, and
when a failed test has no fix.

BoundedRule runs every case of a small tree on the real functions, against an answer worked out here by hand. Its Swift files
take the shapes of the app's own tests: a suite on a shared base class, a screenshot harness that names its approved pictures,
and a fixture one unit test file reads from another. Run with: python3 ios/Tools/test_nightly_rerun.py
"""
import functools
import itertools
import os
import subprocess
import tempfile
import unittest
from unittest import mock

import nightly_rerun as rerun
from sanitizer_crash import FOUND as SANITIZER_CRASH

CHART = "ios/PraiseLineupUITests/ChartStateScreenshots.swift"
SETLIST = "ios/PraiseLineupUITests/SetlistOrderUITests.swift"
IMPORT = "ios/PraiseLineupTests/Import/SongImportTests.swift"
EDITOR = "ios/PraiseLineupTests/Song/SongEditorTests.swift"
BASE = "ios/PraiseLineupUITests/UITestCase.swift"
PICTURE = "ios/ShotBaselines/iphone-402x874/chart-holy.png"


def chart(body="1", helper="1"):
    return f'''import XCTest
@MainActor
final class ChartStateScreenshots: UITestCase {{
    private func open(_ name: String) {{ launch("-plRoute", "chart", "{helper}") }}

    func testPhotographEveryChartState() throws {{
        let shots = try ShotRun(harness: "chart", in: self)
        open("holy {body}")
    }}
}}
'''


def setlist(body="1", comment="1", neighbor="1", spacing=" "):
    return f'''import XCTest
final class SetlistOrderUITests: UITestCase {{
    func testDraggingASongKeepsItsKey() {{
        // the order is read back {comment}
        XCTAssertEqual(app.cells.count, {body})
        XCTAssertEqual(app.chart.label, "G  D{spacing}Em")
    }}

    func testRemovingASongKeepsTheOrder() {{ XCTAssertEqual(app.cells.count, {neighbor}) }}
}}
'''


def importer(body="1", fixture="1"):
    return f'''import XCTest
final class SongImportTests: XCTestCase {{
    static let folder = "songs-{fixture}"

    func testAChordSheetKeepsItsChorus() {{ XCTAssertEqual(parts(Self.folder), {body}) }}
}}
'''


def editor(body="1"):
    return f'''import XCTest
final class SongEditorTests: XCTestCase {{
    func testSavingKeepsTheTitle() {{ XCTAssertEqual(open(SongImportTests.folder), {body}) }}
}}
'''


def base(body="1"):
    return f'''import XCTest
class UITestCase: XCTestCase {{
    func launch(_ arguments: String...) {{ app.launchArguments = arguments + ["{body}"] }}
}}
'''


FIT = "ios/PraiseLineupTests/Screens/ChartFitTests.swift"
FIT_TEST = ("ChartFitTests", "testAutoNeverNeedsMorePagesThanOneColumnAndNeverBreaksAWordOnEveryMeasuredScreen")
OTHER_FIT_TEST = ("ChartFitTests", "testALongWordShrinksTheChart")


def chart_fit(body="1", neighbor="1", name=FIT_TEST[1]):
    return f'''import XCTest
@MainActor
final class ChartFitTests: XCTestCase {{
    func {name}() throws {{
        try SlowTests.chart.skipUnlessAsked()
        XCTAssertEqual(brokenWords(Self.bundledSongs), {body})
    }}

    func testALongWordShrinksTheChart() {{ XCTAssertEqual(size("Hallelujah"), {neighbor}) }}
}}
'''


def tree(chart_file=None, setlist_file=None, import_file=None, editor_file=None, base_file=None):
    return {CHART: chart_file or chart(), SETLIST: setlist_file or setlist(), IMPORT: import_file or importer(),
            EDITOR: editor_file or editor(), BASE: base_file or base()}


CHART_TEST = ("ChartStateScreenshots", "testPhotographEveryChartState")
SETLIST_TEST = ("SetlistOrderUITests", "testDraggingASongKeepsItsKey")
REMOVE_TEST = ("SetlistOrderUITests", "testRemovingASongKeepsTheOrder")
IMPORT_TEST = ("SongImportTests", "testAChordSheetKeepsItsChorus")
EDITOR_TEST = ("SongEditorTests", "testSavingKeepsTheTitle")
FAILABLE = [("iphone", CHART_TEST), ("ipad", SETLIST_TEST), ("ipad", REMOVE_TEST), ("tsan", IMPORT_TEST), ("tsan", EDITOR_TEST)]
OTHERS = {None: None, "app": "ios/PraiseLineup/Stage/StageView.swift", "package": "ios/Packages/ChordKit/Sources/ChordKit/Chord.swift",
          "project": "ios/PraiseLineup.xcodeproj/project.pbxproj", "script": "ios/Tools/nightly_ui_tests.sh",
          "support": "ios/PraiseLineupUITests/Support/ShotRun.swift", "policy": "docs/PRIVACY-POLICY.md"}
OLD_PICTURES, NEW_PICTURES = {PICTURE: "1111111"}, {PICTURE: "2222222"}


def test_id(test):
    return f"{test[0]}/{test[1]}()"


class BoundedRule(unittest.TestCase):
    def setUp(self):
        # The same few file texts are read tens of thousands of times over; their reading does not change.
        for name in ("declarations", "masked", "normalized", "names_used"):
            patch = mock.patch.object(rerun, name, functools.lru_cache(maxsize=None)(getattr(rerun, name)))
            patch.start()
            self.addCleanup(patch.stop)

    def test_every_fix_and_failure_set_asks_for_each_test_it_can_have_changed_or_refuses(self):
        cases = 0
        for chart_change, setlist_change, import_change, editor_change, base_changed, picture_changed, other in itertools.product(
                (None, "body", "helper"), (None, "body", "comment", "neighbor", "spacing"), (None, "body", "fixture"), (None, "body"), (False, True),
                (False, True), OTHERS):
            after = tree(chart(body="2" if chart_change == "body" else "1", helper="2" if chart_change == "helper" else "1"),
                         setlist(body="2" if setlist_change == "body" else "1", comment="2" if setlist_change == "comment" else "1",
                                 neighbor="2" if setlist_change == "neighbor" else "1",
                                 spacing="  " if setlist_change == "spacing" else " "),
                         importer(body="2" if import_change == "body" else "1", fixture="2" if import_change == "fixture" else "1"),
                         editor("2" if editor_change else "1"), base("2" if base_changed else "1"))
            changed = {path: "M" for path, text in tree().items() if after[path] != text}
            if picture_changed:
                changed[PICTURE] = "M"
            if other:
                changed[OTHERS[other]] = "M"
            # What each test is on each of its stages, worked out by hand: whether the fix changes what it runs.
            differs = {("iphone", CHART_TEST): bool(chart_change) or picture_changed, ("ipad", CHART_TEST): bool(chart_change),
                       **{(stage, SETLIST_TEST): setlist_change in ("body", "spacing") for stage in ("iphone", "ipad")},
                       **{(stage, REMOVE_TEST): setlist_change == "neighbor" for stage in ("iphone", "ipad")},
                       ("tsan", IMPORT_TEST): bool(import_change), ("tsan", EDITOR_TEST): bool(editor_change)}
            # A changed test file runs whole, even when only a comment changed.
            touched = dict(differs)
            for stage in ("iphone", "ipad"):
                touched[(stage, SETLIST_TEST)] = touched[(stage, REMOVE_TEST)] = bool(setlist_change)
            forbidden = other is not None or base_changed or import_change == "fixture"
            for size in range(len(FAILABLE) + 1):
                for failed in itertools.combinations(FAILABLE, size):
                    cases += 1
                    case = (chart_change, setlist_change, import_change, editor_change, base_changed, picture_changed, other, failed)
                    refuse = forbidden or any(not differs[f] for f in failed) or not any(touched.values())
                    asked = [(stage, test_id(test)) for stage, test in failed]
                    try:
                        required = rerun.plan_tests(tree(), after, changed, asked, before_pictures=OLD_PICTURES,
                                                    after_pictures=NEW_PICTURES if picture_changed else OLD_PICTURES)
                    except rerun.Refused as e:
                        self.assertTrue(refuse, (case, str(e)))
                        continue
                    self.assertFalse(refuse, case)
                    got = {(t["stage"], (t["suite"], t["name"])): t["why"] for t in required}
                    want = {key: "failed" if key in failed else "changed" for key, t in touched.items() if t or key in failed}
                    self.assertEqual(got, want, case)
        self.assertEqual(cases, 3 * 5 * 3 * 2 * 2 * 2 * 7 * 32)

    def test_a_rerun_passes_only_when_every_required_test_passed(self):
        required = [{"stage": "iphone", "suite": CHART_TEST[0], "name": CHART_TEST[1], "why": "failed"},
                    {"stage": "ipad", "suite": SETLIST_TEST[0], "name": SETLIST_TEST[1], "why": "changed"},
                    {"stage": "tsan", "suite": IMPORT_TEST[0], "name": IMPORT_TEST[1], "why": "changed"}]
        # xcresulttool's result words; "missing" is a test the rerun did not reach, "elsewhere" one it reached on another stage.
        outcomes = [["Passed"], ["Failed"], ["Skipped"], ["Expected Failure"], ["Passed", "Failed"], "missing", "elsewhere"]
        for got in itertools.product(outcomes, repeat=3):
            # What the full run saw each test do, beside passing or failing.
            for earlier in itertools.product((None, "Skipped", "Expected Failure"), repeat=3):
                results = {}
                for test, outcome in zip(required, got):
                    identifier = test_id((test["suite"], test["name"]))
                    if outcome == "elsewhere":
                        results.setdefault("speed", []).append((identifier, "Passed"))
                    elif outcome != "missing":
                        results.setdefault(test["stage"], []).extend((identifier, result) for result in outcome)
                excused = [(t["stage"], t["suite"], t["name"], e) for t, e in zip(required, earlier) if e]
                passes = all(o == ["Passed"] or o == [e] and t["why"] == "changed" for t, o, e in zip(required, got, earlier))
                self.assertEqual(not rerun.judge(required, results, excused), passes, (got, earlier))


class FitOnEverySong(unittest.TestCase):
    """The one test two stages run differently: a sample of the songs under the Thread Sanitizer, every song without it. A pass on
    the sample alone must never stand for every song."""

    def plan(self, after, failed):
        changed = {FIT: "M"} if after != chart_fit() else {}
        return rerun.plan_tests({FIT: chart_fit()}, {FIT: after}, changed, [(stage, test_id(test)) for stage, test in failed])

    def test_every_change_and_failure_of_it_asks_for_every_song_too(self):
        can_fail = [("tsan", FIT_TEST), ("chart", FIT_TEST), ("tsan", OTHER_FIT_TEST)]
        for body, neighbor in itertools.product((False, True), repeat=2):
            after = chart_fit(body="2" if body else "1", neighbor="2" if neighbor else "1")
            for size in range(len(can_fail) + 1):
                for failed in itertools.combinations(can_fail, size):
                    fixed = {FIT_TEST: body, OTHER_FIT_TEST: neighbor}
                    refuse = not (body or neighbor) or any(not fixed[test] for _, test in failed)
                    with self.subTest(body=body, neighbor=neighbor, failed=failed):
                        if refuse:
                            self.assertRaises(rerun.Refused, self.plan, after, failed)
                            continue
                        required = self.plan(after, failed)
                        self.assertEqual({(t["stage"], (t["suite"], t["name"])): t["why"] for t in required},
                                         {key: "failed" if key in failed else "changed" for key in can_fail})
                        self.assertEqual(rerun.selections(required)["chart"], [f"PraiseLineupTests/{FIT_TEST[0]}/{FIT_TEST[1]}"])
                        sample_only = {"tsan": [(test_id(FIT_TEST), "Passed"), (test_id(OTHER_FIT_TEST), "Passed")]}
                        self.assertTrue(rerun.judge(required, sample_only, []))
                        self.assertEqual(rerun.judge(required, {**sample_only, "chart": [(test_id(FIT_TEST), "Passed")]}, []), [])

    def test_a_fix_that_renames_it_is_refused_since_the_run_asks_for_it_by_name(self):
        for failed in ([], [("chart", FIT_TEST)]):
            with self.assertRaisesRegex(rerun.Refused, "every song"):
                self.plan(chart_fit(name="testAutoFitsEverySong"), failed)


class SharedCode(unittest.TestCase):
    """Code one test file declares and another suite's tests run is a shared test helper, however it is reached."""

    def refused(self, before, after):
        with self.assertRaisesRegex(rerun.Refused, "shared test helper"):
            rerun.check_changes(before, after, {path: "M" for path in before if before[path] != after[path]})

    def test_an_initializer_added_to_an_app_type(self):
        def tree_with(value):
            return {IMPORT: importer() + f"extension Song {{\n    init(title: String) {{ self.init(title, key: \"{value}\") }}\n}}\n",
                    # A suite that reads nothing of the other file, so only the initializer can make it shared.
                    EDITOR: "final class SongEditorTests: XCTestCase {\n    func testSaving() {}\n}\n"}
        self.refused(tree_with("G"), tree_with("D"))

    def test_the_set_up_of_a_suite_whose_other_tests_sit_in_an_extension_file(self):
        def tree_with(value):
            suite = importer().replace("    func testA", f"    override func setUp() {{ seed({value}) }}\n\n    func testA")
            return {IMPORT: suite, EDITOR: "extension SongImportTests {\n    func testABridge() {}\n}\n"}
        self.refused(tree_with("1"), tree_with("2"))

    def test_a_test_another_suite_inherits(self):
        def tree_with(body):
            return {IMPORT: importer(body=body).replace("final class", "class"),
                    EDITOR: "final class PictureImportTests: SongImportTests {\n    func testAPicture() {}\n}\n"}
        self.refused(tree_with("1"), tree_with("2"))


    def test_a_name_used_only_inside_a_string_interpolation(self):
        def tree_with(value):
            return {IMPORT: importer() + f'enum Sheet {{ static let verse = "{value}" }}\n',
                    EDITOR: 'final class SongEditorTests: XCTestCase {\n    func testSaving() { open("\\(Sheet.verse)") }\n}\n'}
        self.refused(tree_with("G"), tree_with("D"))

    def test_the_base_class_of_a_suite_whose_other_tests_sit_in_an_extension_file(self):
        def tree_with(parent):
            return {IMPORT: importer().replace("XCTestCase", parent),
                    EDITOR: "extension SongImportTests {\n    func testABridge() {}\n}\n",
                    BASE: base()}
        self.refused(tree_with("XCTestCase"), tree_with("UITestCase"))

    def test_an_inherited_test_declared_in_an_extension(self):
        def tree_with(body):
            return {IMPORT: f"extension SongImportTests {{\n    func testABridge() {{ XCTAssertTrue({body}) }}\n}}\n",
                    EDITOR: "class SongImportTests: XCTestCase {}\nfinal class PictureImportTests: SongImportTests {}\n"}
        self.refused(tree_with("true"), tree_with("false"))

    def test_the_second_name_of_one_let(self):
        def tree_with(value):
            return {IMPORT: importer() + f'let verseSheet: String = "G", chorusSheet = "{value}"\n',
                    EDITOR: "final class SongEditorTests: XCTestCase {\n    func testSaving() { open(chorusSheet) }\n}\n"}
        self.refused(tree_with("C"), tree_with("D"))


# The rows of a finished full run, named as nightly_ui_tests.sh writes them.
ROWS = ["Live sync tests, iPhone 18 Pro", "Two-person phase A, the leader creates a church and publishes",
        "Two-person phase B, the member joins, marks ready and posts", "Two-person phase C, the leader sees the ready mark and posts",
        "Two-person phase D, the member sees the push banner", "Two-person phase E, the two test accounts are deleted",
        "Speed: launch, stage, tab switches", "Release archive, unsigned", "App unit tests, Thread Sanitizer",
        "Chart fit on every song, no sanitizer",
        "Server tests, Thread Sanitizer", "UI suites, iPhone 18 Pro", "UI suites, iPad Pro 11-inch", "Random orders",
        "Pretend server against the real one"]
# The rows whose failed tests a result bundle names, and the stage each is.
NAMING = {ROWS[0]: "live", **{row: "journey" for row in ROWS[1:6]}, ROWS[8]: "tsan", ROWS[9]: "chart",
          ROWS[11]: "iphone", ROWS[12]: "ipad"}
# Real lines of a test run's log: a restarted test process, and a Thread Sanitizer report.
RESTART_LINE = "Restarting after unexpected exit, crash, or test timeout in SongImportTests.testAChordSheetKeepsItsChorus()"
RACE_LINE = "WARNING: ThreadSanitizer: data race (pid=4242)"
FAILED_ID = "SongImportTests/testAChordSheetKeepsItsChorus()"


class FirstRun(unittest.TestCase):
    def rows(self, **changes):
        return [[name, changes.get(name, "passed"), "1", "0", "0", ""] for name in ROWS if changes.get(name) != "missing"]

    def test_a_full_run_is_read_only_when_each_failure_of_it_names_its_tests(self):
        logs = {"clean": ["** TEST EXECUTE FAILED **"], "restarted": [RESTART_LINE], "race": [RACE_LINE],
                # sanitizer_crash.py's line ends a run that tsan_unit_tests.sh then made again, whole.
                "rerun after a sanitizer crash": [RESTART_LINE, SANITIZER_CRASH, "** TEST EXECUTE FAILED **"]}
        summaries = {"named": {"failedTests": 1, "testFailures": [{"testIdentifierString": FAILED_ID}]},
                     "no name": {"failedTests": 1, "testFailures": [{"testIdentifierString": ""}]},
                     "no test": {"failedTests": 0, "testFailures": []},
                     "more failed than named": {"failedTests": 2, "testFailures": [{"testIdentifierString": FAILED_ID}]},
                     "no bundle": None}
        for row, status, exit_status, log, summary in itertools.product(
                ROWS, ("failed", "not run", "missing"), (65, 1, 143), logs, summaries):
            case = (row, status, exit_status, log, summary)
            read = {row: (summaries[summary], logs[log])} if summaries[summary] else {}
            readable = (row in NAMING and status == "failed" and exit_status == 65 and summary == "named" and log != "restarted"
                        and not (log == "race" and NAMING[row] == "tsan"))
            try:
                failed = rerun.first_run_failures(self.rows(**{row: status}), {row: exit_status}, read)
            except rerun.Refused as e:
                self.assertFalse(readable, (case, str(e)))
                continue
            self.assertTrue(readable, case)
            self.assertEqual(failed, [(NAMING[row], FAILED_ID)], case)

    def test_phases_c_and_d_may_not_run_only_after_a_phase_that_named_its_failure(self):
        rows = [r for r in self.rows() if not r[0].startswith(("Two-person phase C", "Two-person phase D"))]
        rows.append(["Two-person phases C and D", "not run", "0", "0", "0", "an earlier phase failed"])
        with self.assertRaisesRegex(rerun.Refused, "did not run"):
            rerun.first_run_failures(rows, {}, {})
        rows = [[r[0], "failed", *r[2:]] if r[0] == ROWS[2] else r for r in rows]
        read = {ROWS[2]: ({"failedTests": 1, "testFailures": [{"testIdentifierString": "TwoDeviceJourney/testPhaseB()"}]}, [])}
        self.assertEqual(rerun.first_run_failures(rows, {ROWS[2]: 65}, read), [("journey", "TwoDeviceJourney/testPhaseB()")])

    def test_a_row_of_anything_else_that_failed_asks_for_a_whole_run(self):
        # Rows the real script writes when something around the tests failed.
        for row in ("build", "the run", "Local server", "Local server of the iPad UI stage", "Mac smoke check", "Random orders", "Pretend server against the real one"):
            with self.assertRaisesRegex(rerun.Refused, "without naming a test"):
                rerun.first_run_failures(self.rows() + [[row, "failed", "0", "0", "0", ""]], {row: 65}, {})


class Fixes(unittest.TestCase):
    """The commit a rerun builds, made by the real git in a scratch repository."""

    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.repo, self.scratch = os.path.join(tmp.name, "repo"), os.path.join(tmp.name, "scratch")
        os.mkdir(self.scratch)
        self.env = dict(os.environ, GIT_CONFIG_GLOBAL=os.devnull, GIT_CONFIG_NOSYSTEM="1", GIT_AUTHOR_NAME="Test",
                        GIT_AUTHOR_EMAIL="test@example.invalid", GIT_COMMITTER_NAME="Test", GIT_COMMITTER_EMAIL="test@example.invalid")
        subprocess.run(["git", "init", "-q", "-b", "main", self.repo], check=True, env=self.env)
        self.files = {**tree(), OTHERS["app"]: "// stage 1\n", "docs/RELEASING.md": "one\n"}
        self.failed = self.commit(self.files)

    def git(self, *args):
        return subprocess.run(["git", "-C", self.repo, *args], env=self.env, capture_output=True, text=True, check=True).stdout.strip()

    def commit(self, files):
        for path, text in files.items():
            os.makedirs(os.path.dirname(os.path.join(self.repo, path)), exist_ok=True)
            with open(os.path.join(self.repo, path), "w") as f:
                f.write(text)
        self.git("add", "-A")
        self.git("commit", "-q", "-m", "a change")
        return self.git("rev-parse", "HEAD")

    def built(self, *fixes):
        made = rerun.apply_fixes(self.repo, self.failed, list(fixes), self.scratch)
        return {path: self.git("show", f"{made}:{path}") + "\n" for path in self.git("ls-tree", "-r", "--name-only", made).split("\n")}

    def test_the_build_is_the_failed_commit_with_only_the_fixs_tests_whatever_main_did_since(self):
        self.commit({OTHERS["app"]: "// stage 2, merged after the failed run\n", "ios/PraiseLineup/New.swift": "// new\n"})
        fix = self.commit({SETLIST: setlist(body="2"), "docs/RELEASING.md": "two\n"})
        self.assertEqual(self.built(fix), {**self.files, SETLIST: setlist(body="2")})
        self.assertEqual(self.git("rev-parse", "HEAD"), fix, "no branch or checkout moved")
        self.assertEqual(self.git("status", "--porcelain"), "")

    def test_a_test_file_main_changed_in_between_takes_only_the_fixs_own_lines(self):
        later = importer(body="1") + "// added on main for a later feature\n"
        self.commit({IMPORT: later})
        fix = self.commit({IMPORT: later.replace("songs-1", "songs-1-fixed")})
        self.assertEqual(self.built(fix)[IMPORT], importer(fixture="1-fixed"))

    def test_a_fix_that_touches_anything_else_is_refused(self):
        for name, path in OTHERS.items():
            if not name:
                continue
            self.git("reset", "-q", "--hard", self.failed)
            fix = self.commit({path: f"// changed with a test, {name}\n", SETLIST: setlist(body=name)})
            with self.subTest(name), self.assertRaisesRegex(rerun.Refused, "the fix changes"):
                self.built(fix)


if __name__ == "__main__":
    unittest.main()
