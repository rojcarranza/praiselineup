#!/usr/bin/env python3
"""Names the groups of slow unit tests a run takes: the groups whose code this branch changes against origin/main.

The unit command passes the answer to the tests, which skip the rest (PraiseLineupTests/Support/SlowTests.swift):

    TEST_RUNNER_PL_SLOW_TESTS="$(python3 ios/Tools/slow_tests.py)" sh ios/Tools/task_simulator.sh run -- xcodebuild ... test

It prints the groups joined by commas, nothing when the branch changes none of their code, and `all` when git cannot say what
changed, so a fault here runs more tests and never fewer. Committed, staged, unstaged and new files all count. The full run takes
every group whatever changed (tsan_unit_tests.sh). Run with `all` as TEST_RUNNER_PL_SLOW_TESTS to take them all by hand, as a test
run by name needs.
"""

import os
import subprocess
import sys

# Every group also comes back on a change to what decides the skip.
ALWAYS = ["ios/PraiseLineupTests/Support/SlowTests.swift", "ios/Tools/slow_tests.py"]

# A path ending in "/" is a folder; any other is a file, or the start of a family of files (ChordChart, ChordChartLayouts).
GROUPS = {
    # ChartFitTests' fits over every bundled song, and ChartPlanPageHeightTests.
    "chart": [
        "ios/PraiseLineup/Screens/Song/ChartFit",
        "ios/PraiseLineup/DesignSystem/Components/ChordChart",
        "ios/PraiseLineup/DesignSystem/Tokens/",
        "ios/PraiseLineup/DesignSystem/Fonts/",
        "ios/Packages/ChordKit/",
        "ios/Packages/Domain/Sources/Domain/Song.swift",
        "ios/Packages/Domain/Sources/Domain/Ink.swift",
        "ios/Packages/Domain/Sources/Domain/SampleGroup.swift",
        "ios/Packages/Domain/Sources/StarterSongs/",
        "ios/PraiseLineupTests/Screens/ChartFitTests.swift",
        "ios/PraiseLineupTests/Screens/ChartPlanPageHeightTests.swift",
        "ios/PraiseLineupTests/Support/BoundedParallel.swift",
        "ios/PraiseLineupTests/Support/LaidOutSize.swift",
    ],
    # The tuner over every string of every tuning, and over the recorded notes.
    "tuner": [
        "ios/Packages/PracticeAudio/",
        "ios/Packages/ChordKit/",
        "ios/PraiseLineupTests/PracticeAudio/Tuner",
        "ios/PraiseLineupTests/Fixtures/Tuner/",
    ],
    # Reading a chord sheet off a picture.
    "imports": [
        "ios/PraiseLineup/Import/",
        "ios/Packages/ChordKit/",
        "ios/Packages/Domain/Sources/Domain/Song.swift",
        "ios/Packages/Domain/Sources/Domain/CCLINumber.swift",
        "ios/PraiseLineupTests/Import/PictureSheetTests.swift",
        "ios/PraiseLineupTests/Import/SongImportTests.swift",
        "ios/PraiseLineupTests/Support/ImportSampleFiles.swift",
    ],
    # Every page that holds unsaved work, opened in the whole app and met with every group and sign-in change.
    "pages": [
        "ios/PraiseLineup/",
        "ios/Packages/Domain/Sources/Domain/",
        "ios/PraiseLineupTests/App/OpenWorkTableTests.swift",
        "ios/PraiseLineupTests/Support/WholeApp.swift",
    ],
}


def groups_for(changed):
    return [name for name, paths in GROUPS.items() if any(file.startswith(tuple(paths + ALWAYS)) for file in changed)]


def changed_files(root):
    def git(*args):
        return subprocess.run(["git", "-C", root, *args], check=True, capture_output=True, text=True).stdout

    base = git("merge-base", "origin/main", "HEAD").strip()
    # --no-renames: a file moved out of a covered folder must still count.
    listed = git("diff", "--name-only", "--no-renames", "-z", base) + git("ls-files", "--others", "--exclude-standard", "-z")
    return [file for file in listed.split("\0") if file]


def main(root):
    try:
        answer = ",".join(groups_for(changed_files(root)))
    except (OSError, subprocess.CalledProcessError) as error:
        print("slow_tests.py: cannot read what changed, so every slow test runs: %s" % error, file=sys.stderr)
        answer = "all"
    print("slow unit tests in this run: %s" % (answer or "none"), file=sys.stderr)
    print(answer)


if __name__ == "__main__":
    main(os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__)))))
