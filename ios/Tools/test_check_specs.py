#!/usr/bin/env python3
"""Tests ios/Tools/check_specs.py, which reruns the TLA+ specs in docs/state-machines.

Intent (issue #1267, "the invariants are written and checked"): a spec whose run answers anything but what its settings file says fails the
check, and so does a run with no answer to read, so a green check always means every rule was looked at. The outputs below are lines TLC 1.8.0
printed for these specs. Run with: python3 ios/Tools/test_check_specs.py (no Java needed)
"""

import os
import shutil
import sys
import tempfile
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import check_specs  # noqa: E402

HOLDS = """Finished computing initial states: 1 distinct state generated at 2026-12-25 19:10:44.
Model checking completed. No error has been found.
136803 states generated, 56678 distinct states found, 0 states left on queue.
The depth of the complete state graph search is 31.
"""
BREAKS_A_RULE = """Error: Invariant LastWordsStay is violated.
Error: The behavior up to this point is:
State 1: <Initial predicate>
2103 states generated, 1204 distinct states found, 322 states left on queue.
"""
NEVER_SETTLES = """Error: Temporal property EditsSettle was violated.

Error: The following behavior constitutes a counter-example:
Finished checking temporal properties in 00s at 2026-12-25 19:10:47
102929 states generated, 44112 distinct states found, 3947 states left on queue.
"""
STOPPED_HALFWAY = """Finished computing initial states: 1 distinct state generated at 2026-12-25 19:10:44.
Progress(12) at 2026-12-25 19:10:47: 959 states generated, 408 distinct states found, 61 states left on queue.
"""
DOES_NOT_PARSE = """***Parse Error***
Was expecting "==== or more Module body"
Error: Parsing or semantic analysis failed.
"""


class SpecChecks(unittest.TestCase):
    def folder(self, files):
        path = tempfile.mkdtemp()
        self.addCleanup(shutil.rmtree, path)
        for name, text in files.items():
            with open(os.path.join(path, name), "w", encoding="utf-8") as fh:
                fh.write(text)
        return path

    def check(self, first_line, status, output):
        folder = self.folder({"SongSync-planned.cfg": first_line + "\nSPECIFICATION Spec\n"})
        return check_specs.check("SongSync-planned", lambda name: (status, output), folder)

    def test_a_run_that_answers_what_its_file_says_passes(self):
        for line, status, output in [
            (r"\* expect: holds", 0, HOLDS), (r"\* expect: violates LastWordsStay", 12, BREAKS_A_RULE),
            (r"\* expect: reaches LastWordsStay", 12, BREAKS_A_RULE), (r"\* expect: violates EditsSettle", 13, NEVER_SETTLES),
        ]:
            passed, said = self.check(line, status, output)
            self.assertTrue(passed, said)

    def test_a_rule_that_breaks_or_holds_when_its_file_says_otherwise_fails(self):
        for line, status, output, named in [
            (r"\* expect: holds", 12, BREAKS_A_RULE, "violates LastWordsStay"), (r"\* expect: holds", 13, NEVER_SETTLES, "violates EditsSettle"),
            (r"\* expect: violates LastWordsStay", 0, HOLDS, "holds"),
            (r"\* expect: violates PhonesAgree", 12, BREAKS_A_RULE, "violates LastWordsStay"),
        ]:
            passed, said = self.check(line, status, output)
            self.assertFalse(passed, said)
            self.assertIn(f"got `{named}`", said)

    def test_a_run_with_no_answer_fails_whatever_was_wanted(self):
        for line in (r"\* expect: holds", r"\* expect: violates LastWordsStay"):
            for status, output in [(137, STOPPED_HALFWAY), (0, STOPPED_HALFWAY), (150, DOES_NOT_PARSE), (0, ""), (None, "stopped after 1200 seconds")]:
                passed, said = self.check(line, status, output)
                self.assertFalse(passed, said)
                self.assertIn("no answer", said)

    def test_a_file_that_does_not_say_what_to_expect_fails(self):
        for line in ("SPECIFICATION Spec", r"\* expect: violates", r"\* expects: holds", r"\* expect: holds maybe"):
            self.assertFalse(self.check(line, 0, HOLDS)[0], line)

    def test_a_spec_with_no_run_and_a_run_with_no_spec_are_named(self):
        folder = self.folder({"SongSync.tla": "", "SongSync-planned.cfg": "", "SetlistSync.tla": "", "Outbox-planned.cfg": ""})
        names, problems = check_specs.names_in(folder, [])
        self.assertEqual(names, ["SongSync-planned"])
        self.assertEqual(problems, ["SetlistSync.tla has no settings file, so nothing checks it", "Outbox-planned.cfg names no spec beside it"])
        self.assertEqual(check_specs.names_in(folder, ["SongSink"])[1][-1], "no spec or run is called SongSink")

    def test_every_settings_file_in_the_repository_says_what_to_expect(self):
        names, problems = check_specs.names_in(check_specs.SPECS, [])
        self.assertEqual(problems, [])
        for name in names:
            with open(os.path.join(check_specs.SPECS, f"{name}.cfg"), encoding="utf-8") as fh:
                self.assertIsNotNone(check_specs.expected(fh.read()), name)


if __name__ == "__main__":
    unittest.main()
