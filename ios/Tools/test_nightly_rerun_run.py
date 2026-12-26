#!/usr/bin/env python3
"""Tests for nightly_ui_tests.sh --rerun, and for what a full run leaves so that it can be rerun.

Intent (issue #1380; the need: "Only the failed and changed tests, on the same app code"): a full run that finished and failed can
be rerun with a fix from main. The rerun builds the failed commit with the fix's test files, runs the failed and changed tests,
and only when all pass marks that failed commit passed, naming both runs. Anything else asks for a whole run.

The real script runs in a scratch nightly folder over scratch checkouts, with the stand-ins test_nightly_stop.py owns for the
simulator tools and an xcodebuild stand-in that writes a result bundle for the tests it was asked to run. The Swift files are
test_nightly_rerun.py's. Run with: python3 ios/Tools/test_nightly_rerun_run.py
"""
import json
import os
import subprocess
import unittest

import nightly_rerun
import release_nightly
import test_nightly_rerun as tree
import test_nightly_stop as stop

FIT_ID = tree.test_id(tree.FIT_TEST)
SETLIST_ID = "SetlistOrderUITests/testDraggingASongKeepsItsKey()"
# PL_FAILS names "<result bundle>:<test id>" words that fail. The summary and test nodes are in xcresulttool's own shapes.
XCODEBUILD = """#!/usr/bin/env python3
import json, os, sys
args = sys.argv[1:]
def after(flag):
    return args[args.index(flag) + 1] if flag in args else ""
bundle = after("-resultBundlePath")
name = os.path.basename(bundle)[:-len(".xcresult")]
with open(os.environ["PL_MARKS"], "a") as f:
    f.write(name + " args: " + " ".join(a for a in args if a.startswith("-only-testing:")) + "\\n")
if "build-for-testing" in args:
    print("** TEST BUILD SUCCEEDED **")
    sys.exit(0)
tests = []
if name.startswith("ui-"):
    tests = ["ChartStateScreenshots/testPhotographEveryChartState()", "SetlistOrderUITests/testDraggingASongKeepsItsKey()",
             "SetlistOrderUITests/testRemovingASongKeepsTheOrder()"]
fit = "ChartFitTests/testAutoNeverNeedsMorePagesThanOneColumnAndNeverBreaksAWordOnEveryMeasuredScreen()"
if name == "chart-fit":
    tests = [fit]
if name == "tsan-app":
    tests = [fit, "ChartFitTests/testALongWordShrinksTheChart()", "SongImportTests/testAChordSheetKeepsItsChorus()", "SongEditorTests/testSavingKeepsTheTitle()"]
def named(variable):
    return [w.split(":", 1)[1] for w in os.environ.get(variable, "").split() if w.split(":", 1)[0] == name]
# A test inside XCTExpectFailure fails without failing the run, and the bundle says so.
failed, expected = named("PL_FAILS"), named("PL_EXPECTS")
if tests:
    only = [a.split("/", 1)[1] for a in args if a.startswith("-only-testing:") and "/" in a]
    if only:
        tests = [t for t in tests if any(t == o + "()" or t.startswith(o + "/") for o in only)]
    os.makedirs(bundle, exist_ok=True)
    with open(os.path.join(bundle, "tests.json"), "w") as f:
        if name in os.environ.get("PL_UNREADABLE", "").split():
            f.write("xcresulttool was cut off")    # the judge stops on it with an error of its own, not a refusal
        else:
            json.dump({"testNodes": [{"nodeType": "Test Case", "nodeIdentifier": t, 
                                   "result": "Failed" if t in failed else "Expected Failure" if t in expected else "Passed"}
                                 for t in tests]}, f)
    with open(os.path.join(bundle, "summary.json"), "w") as f:
        json.dump({"result": "Failed" if failed else "Passed", "failedTests": len(failed), "passedTests": len(tests) - len(failed),
                   "skippedTests": 0, "expectedFailures": 0,
                   "testFailures": [{"testIdentifierString": t, "failureText": "XCTAssertEqual failed"} for t in failed]}, f)
print("** TEST EXECUTE FAILED **" if failed else "** TEST EXECUTE SUCCEEDED **")
sys.exit(65 if failed else 0)
"""
# simctl is test_nightly_stop's; xcresulttool reads what the xcodebuild stand-in wrote into the bundle.
XCRUN = """#!/bin/sh
if [ "$1" = xcresulttool ]; then
  what=$4; p=""; prev=""
  [ "$what" = metrics ] && { echo '[]'; exit 0; }
  for a; do [ "$prev" = --path ] && p=$a; prev=$a; done
  [ -f "$p/$what.json" ] && { cat "$p/$what.json"; exit 0; }
fi
exec "$(dirname "$0")/xcrun-devices" "$@"
"""

STAND_IN_FAILURES = ("Release archive", "Speed:")


def source(name):
    with open(os.path.join(stop.TOOLS, name)) as f:
        return f.read()


class RerunRuns(stop.ScratchCheckouts):
    xcodebuild = XCODEBUILD
    xcrun = XCRUN
    app_files = dict({f"ios/Tools/{n}": source(n) for n in ("nightly_rerun.py", "speed_baseline.py", "speed_baseline.json",
                                                           "check_archive.py")},
                     **{"ios/Tools/with_local_server.sh": stop.LOCAL_SERVER,
                        "ios/Tools/tsan_unit_tests.sh": '#!/bin/sh\nexec xcodebuild "$@"\n',
                        "ios/PraiseLineupUITests/TwoDeviceJourney.swift": stop.JOURNEY_SOURCE},
                     **tree.tree(), **{tree.FIT: tree.chart_fit()})

    def script(self, *args, fails=""):
        done = subprocess.run(["/bin/sh", os.path.join(self.app, "ios/Tools/nightly_ui_tests.sh"), *args, "--no-post"],
                              env=dict(self.env, PL_FAILS=fails), capture_output=True, text=True, timeout=600)
        return done.returncode, done.stdout + done.stderr

    def runs(self):
        folder = os.path.join(self.home, "runs")
        return sorted(os.listdir(folder)) if os.path.isdir(folder) else []

    def read(self, run, name):
        path = os.path.join(self.home, "runs", run, name)
        if not os.path.exists(path):
            return None
        with open(path) as f:
            return f.read()

    def full_run(self, fails):
        """A whole stand-in run of the pushed commit: (commit, run folder's name)."""
        commit = self.git(self.app, "rev-parse", "origin/main").strip()
        self.script(fails=fails)
        return commit, self.runs()[-1]

    def push_fix(self, path, text):
        with open(os.path.join(self.app, path), "w") as f:
            f.write(text)
        self.git(self.app, "commit", "--quiet", "-am", "fix a test")
        self.git(self.app, "push", "--quiet", "origin", "main")
        return self.git(self.app, "rev-parse", "HEAD").strip()

    def test_a_failed_full_run_is_rerun_with_the_fix_and_its_commit_is_then_passed_by_both_runs(self):
        commit, first = self.full_run(f"ui-iphone:{SETLIST_ID}")
        self.assertEqual(self.read(first, "result"), f"failed {commit}\n", self.read(first, "summary.md"))
        self.assertIsNotNone(self.read(first, "complete"), self.read(first, "stages.tsv"))
        # The row names the planner reads are the ones the script writes: only the stand-ins' own stages may fail beside the test.
        failed_rows = [r.split("\t")[0] for r in self.read(first, "stages.tsv").splitlines() if r.split("\t")[1] != "passed"]
        rows = [r.split("\t") for r in self.read(first, "stages.tsv").splitlines()]
        for needed in nightly_rerun.WHOLE_RUN:
            self.assertTrue([r for r in rows if r[0].startswith(needed)], (needed, rows))
        # A speed measurement and an archive check read a real build, so their rows fail here; a real run that passed them
        # reads "passed", which is what the planner needs of them.
        self.assertEqual(sorted(name.split(":")[0] for name in failed_rows),
                         ["Release archive, unsigned", "Speed", "UI suites, iPhone 18 Pro"])
        self.pass_rows(first, *STAND_IN_FAILURES)

        fix = self.push_fix(tree.SETLIST, tree.setlist(body="2"))
        other = self.push_fix(tree.IMPORT, tree.importer(body="2"))
        status, out = self.script("--rerun", commit, "--fix", fix, "--fix", other)
        rerun = self.runs()[-1]
        self.assertNotEqual(rerun, first)
        self.assertEqual(status, 0, out + str(self.read(rerun, "stages.tsv")))
        self.assertEqual(self.read(rerun, "result"), f"passed {commit} rerun {first} {rerun}\n", out)
        self.assertEqual(release_nightly.all_passed_commits(self.home),
                         {commit: f"full run {first} failed and rerun {rerun} passed"})
        self.assertIn(f"This is rerun {rerun} of full run {first}", self.read(rerun, "summary.md"))
        asked = [m for m in self.marks_seen() if m.startswith("ui-") and " args: " in m][-2:]
        # The file changed, so both of its tests run on both devices, the passed ones too.
        suite = "-only-testing:PraiseLineupUITests/SetlistOrderUITests"
        self.assertEqual(sorted(asked), [f"ui-ipad args: {suite}", f"ui-iphone args: {suite}"])
        self.assertIn("tsan-app args: -only-testing:PraiseLineupTests/SongImportTests", self.marks_seen())
        self.assertNotIn(nightly_rerun.CHART_ROW, self.read(rerun, "stages.tsv"), "nothing of the chart fit failed or changed")
        self.assertIsNone(self.read(rerun, "complete"), "a rerun cannot be rerun in place of a full run")

        status, out = self.script("--rerun", commit, "--fix", fix)
        self.assertEqual(status, 4, out)
        self.assertIn("has passed already", out)

    def pass_rows(self, run, *names):
        path = os.path.join(self.home, "runs", run, "stages.tsv")
        with open(path) as f:
            rows = [line.split("\t") for line in f.read().splitlines()]
        with open(path, "w") as f:
            for row in rows:
                f.write("\t".join([row[0], "passed", *row[2:]] if row[0].startswith(names) else row) + "\n")

    def failed_full_run(self):
        commit, first = self.full_run(f"ui-iphone:{SETLIST_ID}")
        self.pass_rows(first, *STAND_IN_FAILURES)
        return commit, first

    def test_a_failure_on_every_song_is_rerun_on_every_song_and_the_sample_alone_passes_nothing(self):
        commit, first = self.full_run(f"chart-fit:{FIT_ID}")
        self.pass_rows(first, *STAND_IN_FAILURES)
        fix = self.push_fix(tree.FIT, tree.chart_fit(body="2"))
        status, out = self.script("--rerun", commit, "--fix", fix, fails=f"chart-fit:{FIT_ID}")
        rows = dict(r.split("\t")[:2] for r in self.read(self.runs()[-1], "stages.tsv").splitlines())
        self.assertNotEqual(status, 0, out)
        self.assertEqual(rows, {nightly_rerun.TSAN_ROW: "passed", nightly_rerun.CHART_ROW: "failed",
                                "Rerun: every failed and changed test": "failed"})
        self.assertEqual(release_nightly.all_passed_commits(self.home), {})

        fix = self.push_fix(tree.FIT, tree.chart_fit(body="3"))
        status, out = self.script("--rerun", commit, "--fix", self.fixes(2)[0], "--fix", fix)
        self.assertEqual(status, 0, out)
        # The stage asks for its one test by name, the full run and the rerun alike.
        asked = [m for m in self.marks_seen() if m.startswith("chart-fit args: ")]
        self.assertEqual(asked, [f"chart-fit args: -only-testing:PraiseLineupTests/{FIT_ID[:-2]}"] * 3)
        self.assertEqual(list(release_nightly.all_passed_commits(self.home)), [commit])

    def fixes(self, count):
        """The newest commits pushed, oldest first."""
        return self.git(self.app, "rev-list", "--reverse", f"-{count}", "HEAD").split()

    def test_a_rerun_whose_test_still_fails_marks_nothing_and_counts_as_that_tests_failure(self):
        commit, first = self.failed_full_run()
        fix = self.push_fix(tree.SETLIST, tree.setlist(body="2"))
        status, out = self.script("--rerun", commit, "--fix", fix, fails=f"ui-ipad:{SETLIST_ID}")
        rerun = self.runs()[-1]
        self.assertNotEqual(status, 0, out)
        self.assertIsNone(self.read(rerun, "result"), out)
        self.assertIn("Rerun: every failed and changed test\tfailed", self.read(rerun, "stages.tsv"))
        self.assertEqual(release_nightly.all_passed_commits(self.home), {})
        # The same fix again would be a retry.
        status, out = self.script("--rerun", commit, "--fix", fix)
        self.assertEqual(status, 4, out)
        self.assertIn("nothing is retried", out)

    def test_a_failure_the_fix_only_expects_is_not_run_again_with_the_same_fix(self):
        commit, first = self.failed_full_run()
        fix = self.push_fix(tree.SETLIST, tree.setlist(body="2"))
        # The full run did not see this test fail as expected, so the judge does not excuse it.
        self.env["PL_EXPECTS"] = f"ui-ipad:{SETLIST_ID}"
        status, out = self.script("--rerun", commit, "--fix", fix)
        self.assertNotEqual(status, 0, out)
        self.assertEqual(release_nightly.all_passed_commits(self.home), {})
        del self.env["PL_EXPECTS"]
        status, out = self.script("--rerun", commit, "--fix", fix)
        self.assertEqual(status, 4, out)
        self.assertIn("nothing is retried", out)

    def test_a_rerun_whose_judge_crashes_marks_nothing(self):
        commit, first = self.failed_full_run()
        fix = self.push_fix(tree.SETLIST, tree.setlist(body="2"))
        self.env["PL_UNREADABLE"] = "ui-ipad"
        status, out = self.script("--rerun", commit, "--fix", fix)
        rerun = self.runs()[-1]
        self.assertNotEqual(status, 0, out)
        self.assertIsNone(self.read(rerun, "result"), out)
        self.assertIn("could not be judged", self.read(rerun, "stages.tsv"))

    def test_a_refused_rerun_runs_nothing_and_leaves_no_run_folder_or_lock(self):
        commit, first = self.failed_full_run()
        fix = self.push_fix("ios/Tools/with_local_server.sh", stop.LOCAL_SERVER + "# changed\n")
        marks = self.marks_seen()
        status, out = self.script("--rerun", commit, "--fix", fix)
        self.assertEqual(status, 4, out)
        self.assertIn("the fix changes the run's own scripts", out)
        self.assertIn("--again", out)
        self.assertEqual(self.runs(), [first])
        self.assertEqual(self.marks_seen(), marks, "a stage ran")
        self.assertFalse(os.path.exists(os.path.join(self.home, "lock")))

    def test_a_run_of_chosen_stages_or_one_that_was_stopped_is_not_marked_finished(self):
        self.script("--only", "tsan")
        self.assertIsNone(self.read(self.runs()[-1], "complete"))
        done = subprocess.run(["/bin/sh", os.path.join(self.app, "ios/Tools/nightly_ui_tests.sh"), "--no-post", "--again"],
                              env=dict(self.env, PL_NIGHTLY_TOTAL_LIMIT="600", PL_NIGHTLY_END_RESERVE="600"),
                              capture_output=True, text=True, timeout=600)
        stopped = self.runs()[-1]
        self.assertIn("no time was left", self.read(stopped, "build.log"), done.stderr)
        self.assertIsNone(self.read(stopped, "complete"))


if __name__ == "__main__":
    unittest.main()
