#!/usr/bin/env python3
"""Tests ios/Tools/check_settings_reads.py, the check that keeps settings in the UI tests' data root (TECH-SPEC section 16).

Intent (issue #1288): a new `UserDefaults.standard` or `@AppStorage` outside the data root fails, and the uses the project had when the
check was added pass by their count in ios/Tools/known_findings.tsv. Run with: python3 ios/Tools/test_check_settings_reads.py
"""

import contextlib
import io
import os
import shutil
import sys
import tempfile
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import check_settings_reads as lint  # noqa: E402
from known_findings import LIST  # noqa: E402

SCREEN = "ios/PraiseLineup/Screens/SettingsScreen.swift"
LAUNCH = "ios/PraiseLineup/App/LaunchState.swift"
# Lines of the app.
READ = 'if UserDefaults.standard.bool(forKey: "plDesignSystem") {\n}\n'
TWO_READS = ('UserDefaults.standard.object(forKey: "showStarterSongs") == nil ? nil : '
             'UserDefaults.standard.bool(forKey: "showStarterSongs")\n')


class SettingsReadsTests(unittest.TestCase):
    def run_on(self, files):
        """The command's status and output on a working copy that holds only these files."""
        root = tempfile.mkdtemp()
        self.addCleanup(shutil.rmtree, root)
        for path, text in files.items():
            full = os.path.join(root, path)
            os.makedirs(os.path.dirname(full), exist_ok=True)
            with open(full, "w", encoding="utf-8") as fh:
                fh.write(text)
        out = io.StringIO()
        with contextlib.redirect_stdout(out):
            status = lint.main(root)
        return status, out.getvalue()

    def assert_uses(self, count, text):
        self.assertEqual(len(lint.findings_in(SCREEN, text)), count, text)

    def test_a_read_of_the_standard_defaults_fails_and_names_its_line(self):
        status, out = self.run_on({SCREEN: "// The component gallery.\n" + READ})
        self.assertEqual(status, 1)
        self.assertIn(SCREEN + ":2: UserDefaults.standard", out)

    def test_the_standard_defaults_written_short_are_one_use(self):
        for text in ["public nonisolated(unsafe) static var current: UserDefaults = .standard\n",
                     "init(defaults: UserDefaults = .standard, store: ChordTimingStore = .standard) {}\n",
                     "static let defaults: UserDefaults = current?.suite ?? .standard\n",
                     "static let defaults: UserDefaults =\n    current?.suite\n    ?? .standard\n",
                     "public var suite: UserDefaults { UserDefaults(suiteName: Self.suiteName(for: id)) ?? .standard }\n",
                     "let suite: UserDefaults = UserDefaults(suiteName: groupID) ?? .standard\n",
                     "let defaults = UserDefaults\n    .standard\n"]:
            with self.subTest(text):
                self.assert_uses(1, text)

    def test_app_storage_on_the_standard_defaults_fails(self):
        for text in ['@AppStorage("appearance") private var appearance = "Auto"\n',
                     '@AppStorage("appearance", store: .standard) private var appearance = "Auto"\n',
                     '@AppStorage("appearance", store: nil) private var appearance = "Auto"\n',
                     '@AppStorage("appearance", store: UserDefaults.standard) private var appearance = "Auto"\n']:
            with self.subTest(text):
                self.assert_uses(1, text)

    def test_settings_in_the_data_root_pass(self):
        for text in ["init(defaults: UserDefaults = DataRoot.defaults) { self.defaults = defaults }\n",
                     "private let defaults: UserDefaults\n",
                     '@AppStorage("appearance", store: DataRoot.defaults) private var appearance = "Auto"\n',
                     '@AppStorage(Self.key(for: id), store: DataRoot.defaults) private var appearance = "Auto"\n']:
            with self.subTest(text):
                self.assert_uses(0, text)

    def test_another_types_standard_passes(self):
        for text in ["init(queue: DiagnosticsQueue = .standard, baseURL: @escaping @Sendable () -> URL) {}\n",
                     "init(defaults: UserDefaults = DataRoot.defaults, store: ChordTimingStore = .standard) {}\n",
                     "private let defaults: UserDefaults = DataRoot.defaults\nprivate let store: ChordTimingStore = .standard\n",
                     "tuner.setReferenceA(TunerReference.standard)\n"]:
            with self.subTest(text):
                self.assert_uses(0, text)

    def test_a_comment_passes_and_code_beside_or_inside_a_string_does_not(self):
        self.assert_uses(0, "/// person's app does: `UserDefaults.standard` and the Application Support folder.\n/* @AppStorage */\n")
        self.assert_uses(1, 'let url = saved ?? URL(string: "http://127.0.0.1:9")!; let id = UserDefaults.standard.string(forKey: "plServer")\n')
        self.assert_uses(1, 'Text("Server \\(UserDefaults.standard.string(forKey: "plServer") ?? "")")\n')

    def test_the_listed_count_passes_and_one_more_on_the_same_line_fails(self):
        listed = {LIST: f"settings-reads\t{LAUNCH}\t2\n"}
        self.assertEqual(self.run_on({**listed, LAUNCH: TWO_READS})[0], 0)
        status, out = self.run_on({**listed, LAUNCH: TWO_READS.replace("\n", " || UserDefaults.standard.bool(forKey: \"plNew\")\n")})
        self.assertEqual(status, 1)
        self.assertEqual(out.count(LAUNCH + ":1: "), 3)

    def test_the_app_its_extensions_and_the_packages_are_read(self):
        for path in [SCREEN, "ios/PraiseLineupWidget/NextDateWidget.swift", "ios/PraiseLineupNotifications/NotificationService.swift",
                     "ios/PraiseLineupShare/ShareViewController.swift", "ios/Shared/ReminderSongs.swift",
                     "ios/Packages/PracticeAudio/Sources/PracticeAudio/PracticeDefaults.swift"]:
            with self.subTest(path):
                self.assertEqual(self.run_on({path: READ})[0], 1)

    def test_the_data_root_itself_and_the_tests_are_not_read(self):
        for path in ["ios/Packages/Domain/Sources/Domain/DataRoot.swift", "ios/PraiseLineup/Account/LaunchDataRoot.swift",
                     "ios/PraiseLineupTests/App/DeviceEraseTests.swift", "ios/Packages/Domain/Tests/DomainTests/MetronomeTests.swift"]:
            with self.subTest(path):
                self.assertEqual(self.run_on({path: READ})[0], 0)

    def test_the_working_copy_has_no_new_use(self):
        self.assertEqual(lint.new_findings(lint.ROOT, "settings-reads", lint.findings(lint.ROOT)), [])


if __name__ == "__main__":
    unittest.main()
