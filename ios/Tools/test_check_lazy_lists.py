#!/usr/bin/env python3
"""Tests ios/Tools/check_lazy_lists.py, the lint step behind PLList (docs/ARCHITECTURE.md, "Songs read model"; PLS-1234 part 3).

Intent: a ForEach over a collection the store keeps fails the lint, in a stack, a PLListGroup or a Menu alike; a ForEach over a screen's own
short list, one named in a comment or a string, and PLList's own file pass. Run with: python3 ios/Tools/test_check_lazy_lists.py
"""

import contextlib
import io
import os
import sys
import tempfile
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import check_lazy_lists as lint  # noqa: E402


def tree(files):
    """A temporary working copy holding the given Swift files, by path from its top."""
    root = tempfile.mkdtemp()
    for path, text in files.items():
        full = os.path.join(root, path)
        os.makedirs(os.path.dirname(full), exist_ok=True)
        with open(full, "w", encoding="utf-8") as fh:
            fh.write(text)
    return root


def run(files):
    out = io.StringIO()
    with contextlib.redirect_stdout(out):
        status = lint.main(tree(files))
    return status, out.getvalue()


SCREEN = lint.APP + "/Screens/Library/CombineScreen.swift"
LISTS = "ios/PraiseLineup/DesignSystem/Components/Lists.swift"


class LazyListLintTests(unittest.TestCase):
    def test_a_foreach_over_the_listed_songs_fails_and_names_its_line(self):
        status, out = run({SCREEN: "struct S {\n    var body: some View {\n        Menu { ForEach(store.songs) { Button($0.title) {} } }\n    }\n}\n"})
        self.assertEqual(status, 1)
        self.assertIn(SCREEN + ":3: ForEach over store.songs", out)

    def test_each_named_collection_fails_through_the_store_or_the_model(self):
        for name in lint.COLLECTIONS:
            for owner in ("store", "store.library", "model"):
                status, out = run({SCREEN: f"let v = ForEach({owner}.{name}, id: \\.id) {{ _ in }}\n"})
                self.assertEqual(status, 1, f"{owner}.{name}")

    def test_a_call_that_returns_a_collection_fails_with_its_arguments_beside_it(self):
        status, _ = run({SCREEN: "ForEach(store.setlistChoices(besides: lineup), id: \\.id) { _ in }\n"})
        self.assertEqual(status, 1)

    def test_a_local_set_from_a_store_read_fails_where_it_is_looped_over(self):
        text = "var body: some View {\n    let months = Self.months(store.earlierDates())\n    ScrollView {\n        ForEach(months, id: \\.id) { _ in }\n    }\n}\n"
        status, out = run({SCREEN: text})
        self.assertEqual(status, 1)
        self.assertIn(SCREEN + ":4: ForEach over store.earlierDates", out)

    def test_a_local_set_from_another_such_local_fails_too(self):
        text = "var body: some View {\n    let dates = store.lineupDates()\n    let items = Merged.of(dates: dates)\n    ForEach(items) { _ in }\n}\n"
        status, out = run({SCREEN: text})
        self.assertEqual(status, 1)
        self.assertIn("ForEach over store.lineupDates", out)

    def test_a_local_of_another_block_with_the_same_name_passes(self):
        text = "var a: some View {\n    let found = model.songs(in: scope)\n    Text(\"x\")\n}\nvar b: some View {\n    ForEach(hits) { entry, found in ForEach(found.first) { _ in } }\n}\n"
        status, out = run({SCREEN: text})
        self.assertEqual((status, out), (0, "\n"))

    def test_the_stores_two_a_group_answer_passes(self):
        status, out = run({SCREEN: "let dates = store.earlierDates(perGroup: 2)\nForEach(dates) { _ in }\n"})
        self.assertEqual((status, out), (0, "\n"))

    def test_a_short_list_of_the_screens_own_passes(self):
        status, out = run({SCREEN: "ForEach(store.groups) { _ in }\nForEach(store.parts, id: \\.self) { _ in }\nForEach(entries) { _ in }\n"})
        self.assertEqual((status, out), (0, "\n"))

    def test_a_name_in_a_comment_or_a_string_passes(self):
        status, _ = run({SCREEN: '// ForEach(store.songs) { }\nlet s = "ForEach(store.songs)"\n'})
        self.assertEqual(status, 0)

    def test_a_collection_that_is_the_second_argument_is_not_the_data(self):
        status, _ = run({SCREEN: "ForEach(entries, id: \\.store.songs) { _ in }\n"})
        self.assertEqual(status, 0)

    def test_pllists_own_file_passes(self):
        status, _ = run({LISTS: "ForEach(store.songs) { _ in }\n"})
        self.assertEqual(status, 0)

    def test_the_working_copy_has_no_finding(self):
        self.assertEqual(lint.findings(lint.ROOT), [])


if __name__ == "__main__":
    unittest.main()
