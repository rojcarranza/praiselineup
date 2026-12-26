#!/usr/bin/env python3
"""Tests for the commits ios/Tools/release.py reads into the change log draft and the proposed version (PLS-311 plan A, task 2;
PLS-813 part 2; PLS-879; PLS-904).

Intent (PLS-311, the captain's words: "how about the plan for Production application release, versioning, change log and
infrastructure for production?"): a change log drafted from commit subjects. PLS-879: the version is proposed from the same
subjects, by the rule the captain chose. PLS-904: the scope `tools` names both the developer tools and the app's Tools tab, so the
files a `tools` commit changes decide whether it counts. Issue #1414: the same holds for a commit of any scope. The fixtures are
throwaway git repositories with this project's real commit subjects and the files those commits changed.
Run with: python3 ios/Tools/test_release_changelog.py
"""

import os
import re
import unittest

import release
from release_fixture import SUBJECTS, TOOLS, ReleaseCase

# A file the app is built from, so a commit that changes it is left out only by its type, scope or place in the history.
APP_FILE = "ios/PraiseLineup/App.swift"


class ChangeLogTests(ReleaseCase):
    def change(self, subject, *paths):
        for rel in paths:
            self.repo.write(rel, subject + "\n")
        self.repo.commit(subject)

    def test_changelog_is_drafted_after_the_upload_from_the_commits_the_build_holds(self):
        # PLS-813 part 2: the change log follows the upload; commits merged after the uploaded commit are not in the build.
        self.change("feat: old thing", APP_FILE)
        self.repo.git("tag", "-a", "v0.1.5", "-m", "x")
        for s in SUBJECTS:
            self.change(s, APP_FILE)
        with self.assertRaises(release.ReleaseError) as raised:
            release.cmd_changelog(self.root, "0.2.0", "2026-12-01")
        self.assertIn("after the upload", str(raised.exception))
        self.repo.git("tag", "-a", "v0.2.0-b1", "-m", "x")
        self.repo.git("tag", "-a", "v0.2.0", "-m", "x")  # the App Store tag on the same build is no earlier release
        self.change("feat: merged after the upload", APP_FILE)
        section = release.cmd_changelog(self.root, "0.2.0", "2026-12-01")
        self.assertIn("## [0.2.0] - 2026-12-01", section)
        self.assertIn("### Added\n\n- use the updated Praise Lineup logo in the app and design system\n- start over, sign out and delete with keep-or-erase choices\n", section)
        self.assertIn("### Fixed\n\n- fix the tuner", section)
        self.assertIn("### Changed (breaking)\n\n- drop the old sign-in", section)
        for left_out in ("tech spec", "test server", "wrapper", "Google and Spotify", "old thing", "after the upload"):
            self.assertNotIn(left_out, section)
        text = release.read(os.path.join(self.root, release.CHANGELOG))
        self.assertTrue(text.index("[Unreleased]") < text.index("[0.2.0]"))
        with self.assertRaises(release.ReleaseError):
            release.cmd_changelog(self.root, "0.2.0", "2026-12-01")

    def test_the_change_log_starts_after_the_newest_lower_versions_upload_tag_not_the_last_app_store_tag(self):
        # PLS-879 part 3: no App Store tag exists yet, and the draft must still start where the testers' last build ended.
        self.change("feat: shipped to testers in 0.2.2", APP_FILE)
        self.repo.git("tag", "-a", "v0.2.2-b3.1", "-m", "x")
        self.change("fix(tuner): fixed in 0.2.3", APP_FILE)
        self.repo.git("tag", "-a", "v0.2.3-b4", "-m", "x")
        self.change("feat(lineups): added in 0.3.0", APP_FILE)
        self.repo.git("tag", "-a", "v0.3.0-b5", "-m", "x")
        self.change("feat(stage): added in 0.4.0", APP_FILE)
        self.repo.git("tag", "-a", "v0.4.0-b6", "-m", "x")
        section = release.cmd_changelog(self.root, "0.3.0", "2026-12-01")
        self.assertEqual(section, "## [0.3.0] - 2026-12-01\n\n### Added\n\n- added in 0.3.0\n\n")
        self.assertEqual(release.lower_version_tag(self.root, "HEAD", "0.3.0"), "v0.2.3-b4")
        self.assertEqual(release.lower_version_tag(self.root, "HEAD", "0.2.2"), None)

    def test_a_tools_commit_reaches_the_change_log_only_when_it_changes_the_app(self):
        # PLS-904: the scope `tools` names both the developer tools in ios/Tools and the app's Tools tab, and the 0.3.0 draft left out
        # the metronome's feat(tools) commits. The subjects and their files are this project's own commits.
        self.change("fix(tuner): fixed in 0.2.3", "ios/PraiseLineup/Screens/Tools/TunerTool.swift")
        self.repo.git("tag", "-a", "v0.2.3-b6.1", "-m", "x")
        self.change("feat(tools): the metronome opens on Free when the next date has no songs",
                    "ios/PraiseLineup/Screens/Tools/MetronomeWalk.swift", "ios/PraiseLineupTests/Screens/MetronomeWalkTests.swift", "docs/PRD.md")
        self.change("fix(tools): stop task_simulator.sh when the simulator list cannot be read", "ios/Tools/task_simulator.sh", "CLAUDE.md")
        self.change("fix(tools): put the TelemetryDeck app id into every TestFlight upload",
                    "ios/Config/TelemetryDeck.xcconfig", "ios/Tools/release.py", "docs/RELEASING.md")
        self.change("fix(tools): the metronome's Save for team saves this Sunday's tempo",
                    "docs/TECH-SPEC.md", "ios/PraiseLineup/Domain/Store+Lineup.swift", "ios/PraiseLineupUITests/MetronomeToolUITests.swift")
        self.change("feat(tools): name the failing tests and commits of a failed full run, and mark the tested commit",
                    "ios/Tools/nightly_summary.py", "ios/Tools/test_nightly_failures.py", "docs/CI-CD.md")
        self.repo.git("tag", "-a", "v0.3.0-b7", "-m", "x")
        section = release.cmd_changelog(self.root, "0.3.0", "2026-12-01")
        self.assertEqual(section, "## [0.3.0] - 2026-12-01\n\n"
                                  "### Added\n\n- the metronome opens on Free when the next date has no songs\n\n"
                                  "### Fixed\n\n- the metronome's Save for team saves this Sunday's tempo\n\n")

    def test_a_commit_that_changes_no_app_file_stays_out_of_the_change_log_whatever_its_scope(self):
        # Issue #1414: the 0.7.0 draft listed developer-only commits scoped ios and server, and a chore!, among the app's changes.
        # The subjects and their files are this project's own commits.
        self.repo.git("tag", "-a", "v0.6.0-b11", "-m", "x")
        self.change("fix(ios): fail a hand unit test run whose test process died uncounted",
                    "docs/TECH-SPEC.md", "ios/README.md", "ios/Tools/gate_unit_tests.sh", "ios/Tools/test_gate_unit_tests.py")
        self.change("fix(server): stop a test server run whose backend clone is behind its origin",
                    ".claude/skills/ios-tests/SKILL.md", "ios/README.md", "ios/Tools/with_local_server.sh")
        self.change("feat(ios): delete closed tasks' simulators when a task starts one", "CLAUDE.md", "ios/README.md", "ios/Tools/task_simulator.sh")
        self.change("chore!: remove the baseline tool and its push gate", ".githooks/pre-push", "AGENTS.md", "docs/CI-CD.md", "scripts/test_pre_push_hook.py")
        self.change("fix(ios): steady the sign-in UI tests and record the speed baseline on the nightly Mac",
                    "ios/PraiseLineupUITests/FirstRunUITests.swift", "ios/Tools/speed_baseline.json")
        self.change("fix(editor): show the chart box's whole border while typing",
                    "design-system/README.md", "ios/PraiseLineup/Screens/Library/SongEditorChartTextView.swift", "ios/PraiseLineupUITests/EditorUITests.swift")
        self.change("fix(ios): answer the encryption export question in Info.plist", "ios/Info.plist")
        self.repo.git("tag", "-a", "v0.7.0-b12", "-m", "x")
        self.assertEqual(release.cmd_changelog(self.root, "0.7.0", "2026-12-26"),
                         "## [0.7.0] - 2026-12-26\n\n### Fixed\n\n- answer the encryption export question in Info.plist\n"
                         "- show the chart box's whole border while typing\n\n")

    def test_the_app_files_are_the_ones_the_projects_app_targets_build_from(self):
        # A folder, package, Info.plist or entitlements file the list lacks drops the commits that change only it from the draft.
        project = release.read(os.path.join(os.path.dirname(os.path.dirname(TOOLS)), release.PBXPROJ))
        folders = re.findall(r"isa = PBXFileSystemSynchronizedRootGroup; path = (\w+);", project)
        packages = re.findall(r"relativePath = (Packages/\w+);", project)
        settings = re.findall(r"\t(?:INFOPLIST_FILE|CODE_SIGN_ENTITLEMENTS) = ([\w.]+);", project)
        expected = {f"ios/{f}/" for f in folders if not f.endswith("Tests")} | {f"ios/{p}/Sources/" for p in packages} | {f"ios/{s}" for s in settings}
        self.assertEqual(set(release.APP_FILES), expected)

    def test_a_tools_commit_raises_the_proposed_version_only_when_it_changes_the_app(self):
        # PLS-904: the proposal reads the commits the change log draft reads, so a Tools-tab feat filed under `tools` raises the
        # version and a developer-tool feat raises nothing.
        self.repo.git("tag", "-a", "v0.2.3-b6.1", "-m", "x")
        for subject, paths, expected in (
                ("feat(tools): name the failing tests and commits of a failed full run, and mark the tested commit",
                 ("ios/Tools/nightly_summary.py", "docs/CI-CD.md"), None),
                ("fix(tools): keep the open group's next date pickable in the metronome's Choose a lineup",
                 ("ios/PraiseLineup/Screens/Tools/MetronomeLineupChooser.swift", "ios/README.md"), "0.2.4"),
                ("feat(tools): choose an earlier lineup in the metronome",
                 ("ios/PraiseLineup/Screens/Tools/MetronomeTool.swift", "design-system/README.md"), "0.3.0")):
            self.change(subject, *paths)
            found = release.propose_version(self.root, "HEAD")
            self.assertEqual(found and found[0], expected, subject)
        self.assertEqual(release.propose_version(self.root, "HEAD")[2], {"fix": 1, "feat": 1})

    def test_the_proposal_after_1_0_0_raises_the_first_number_only_for_a_breaking_change(self):
        self.ready_repo()
        self.repo.git("tag", "-a", "v1.4.2-b30", self.passed, "-m", "x")
        for subject, expected in (("fix: a slip", "1.4.3"), ("feat: a thing", "1.5.0"), ("feat!: removes a thing", "2.0.0")):
            self.change(subject, APP_FILE)
            self.assertEqual(release.propose_version(self.root, "HEAD")[0], expected, subject)

    def test_the_proposed_version_follows_the_commits_since_the_newest_upload(self):
        # PLS-879 part 2, the captain's choice: before 1.0.0 a feat or a breaking change raises the middle number, a fix or perf
        # the last, and commits that do not reach the change log raise nothing.
        self.ready_repo()
        self.repo.git("tag", "-a", "v0.2.3-b6.1", self.passed, "-m", "x")
        self.assertIsNone(release.propose_version(self.root, "HEAD"), "nothing since the upload")
        for subject, expected in (("chore: housekeeping", None), ("test(tuner): more tests", None), ("fix(gate): a gate fix", None), ("feat(release): a release-tool change", None),
                                  ("fix(tuner): a slip", "0.2.4"), ("perf(stage): faster", "0.2.4"), ("feat(lineups): a thing", "0.3.0"),
                                  ("fix(tuner): another slip", "0.3.0"), ("refactor!: new data model", "0.3.0")):
            self.change(subject, APP_FILE)
            found = release.propose_version(self.root, "HEAD")
            self.assertEqual(found and found[0], expected, subject)
        self.assertEqual(release.propose_version(self.root, "HEAD")[1:], ("v0.2.3-b6.1", {"fix": 2, "perf": 1, "feat": 1, "breaking": 1}))
        release.write_version(self.root, "0.2.3", "6.1")
        self.assertEqual(release.cmd_bump(self.root, None).split(";")[0], "Version 0.2.3 -> 0.3.0 in " + release.PBXPROJ)
        release.write_version(self.root, "1.0.0", "6.1")  # a hand-typed 1.0.0 must not silently drop to the proposed 0.3.0
        with self.assertRaises(release.ReleaseError) as raised:
            release.cmd_bump(self.root, None)
        self.assertIn("already holds 1.0.0", str(raised.exception))


if __name__ == "__main__":
    unittest.main()
