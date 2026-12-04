#!/usr/bin/env python3
"""Tests for hot_reload_wait.py, the wait command of a hot reload session (ios/Tools/hot_reload.sh).

Intent (the approved hot reload plan): after an agent saves a Swift file, the wait command answers for that save with an exit code:
0 reloaded, 1 compile errors printed as file:line, 2 rebuild needed, 3 timeout with a hint. It never answers with the outcome of an
earlier save of the same file.

Each test runs the wait as `hot_reload.sh wait` does, on a session folder holding events.jsonl and output.txt. The event lines are copied
from a session on an iPhone 18 Pro simulator (Xcode 27.2, InjectionLite 3.0.3), and the output from that session's app, with the
working copy's folder renamed. Run with: python3 ios/Tools/test_hot_reload_wait.py
"""

import argparse
import contextlib
import io
import json
import os
import shutil
import sys
import tempfile
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import hot_reload_wait  # noqa: E402

# A session's start, then a value edit that reloaded.
READY = [
    {"event": "boot", "t": 1796362562.379766},
    {"dirs": "/Users/dev/praiselineup,/Users/dev/session/watch", "event": "watching", "t": 1796362562.55},
    {"event": "ready", "t": 1796362563.457171},
]
RELOADED = [
    {"event": "compiling", "file": "MyPartTiles.swift", "t": 1796362549.327903},
    {"compileMs": 405, "event": "compiled", "file": "MyPartTiles.swift", "t": 1796362549.732779},
    {"event": "reloaded", "file": "MyPartTiles.swift", "ms": 893, "t": 1796362550.221103},
]
# An edit that does not compile: InjectionLite first tries the compile command it kept, which fails without a word, then the one it
# finds in the build log again.
FAILED = [
    {"event": "compiling", "file": "MyPartTiles.swift", "t": 1796362563.6455941},
    {"event": "compiling", "file": "MyPartTiles.swift", "t": 1796362571.7171071},
    {"event": "failed", "file": "MyPartTiles.swift", "ms": 7984, "t": 1796362579.701175},
]
REBUILD = [
    {"event": "compiling", "file": "MyPartTiles.swift", "t": 1796362380.12},
    {"compileMs": 401, "event": "compiled", "file": "MyPartTiles.swift", "t": 1796362380.52},
    {
        "event": "rebuild",
        "file": "MyPartTiles.swift",
        "ms": 610,
        "reason": "the edit changes what a view is made of or a type's stored properties",
        "t": 1796362380.73,
        "views": ["PraiseLineup.MyPartTiles.body"],
    },
]
OUTPUT = """\U0001f525 \U0001f504 [MyPartTiles.swift] Recompiling
\U0001f525 Current log: /Users/dev/session/build/Logs/Build/EBB04EDE-3D5E-4481-9FD6-15AB92FFA64B.xcactivitylog
\U0001f525 ❌ Compilation failed:
/Users/dev/praiselineup/ios/PraiseLineup/Screens/MyPartTiles.swift:38:52: error: cannot find 'notAName' in scope
36 |                 PLWholeWords(plLocalizedString(plays.rawValue)).plText(.caption, color: PLColor.textPrimary)
37 |             }
38 |             .frame(maxWidth: .infinity, minHeight: notAName).padding(.horizontal, 4).padding(.vertical, PLSpace.s4)
   |                                                    `- error: cannot find 'notAName' in scope

\U0001f525 \U0001f504 [MyPartTiles.swift] Recompiling
"""
# The same file failing at another line in an earlier save, before the output above.
EARLIER_OUTPUT = """\U0001f525 ❌ Compilation failed:
/Users/dev/praiselineup/ios/PraiseLineup/Screens/MyPartTiles.swift:12:9: error: expected expression

"""


class WaitTests(unittest.TestCase):
    def setUp(self):
        self.dir = tempfile.mkdtemp()
        self.addCleanup(shutil.rmtree, self.dir)
        self.source = os.path.join(self.dir, "MyPartTiles.swift")
        with open(self.source, "w") as source:
            source.write("struct MyPartTiles {}\n")

    def session(self, events, output="", saved_before=None):
        """Writes the session folder, and sets the file's last change just before the first compile of the events given."""
        with open(os.path.join(self.dir, "events.jsonl"), "w") as log:
            for event in events:
                log.write(json.dumps(event) + "\n")
        with open(os.path.join(self.dir, "output.txt"), "w") as text:
            text.write(output)
        saved = saved_before["t"] - 0.2
        os.utime(self.source, (saved, saved))

    def wait(self, timeout=2):
        out = io.StringIO()
        with contextlib.redirect_stdout(out):
            code = hot_reload_wait.wait_reload(argparse.Namespace(file=self.source, dir=self.dir, timeout=timeout))
        return code, out.getvalue()

    def test_a_reload_exits_0(self):
        self.session(READY + RELOADED, saved_before=RELOADED[0])
        code, out = self.wait()
        self.assertEqual(code, 0)
        self.assertEqual(out, "reloaded MyPartTiles.swift in 893 ms\n")

    def test_a_compile_error_exits_1_with_the_last_failures_errors_at_file_and_line(self):
        self.session(READY + FAILED, EARLIER_OUTPUT + OUTPUT, saved_before=FAILED[0])
        code, out = self.wait()
        self.assertEqual(code, 1)
        self.assertEqual(
            out, "/Users/dev/praiselineup/ios/PraiseLineup/Screens/MyPartTiles.swift:38:52: error: cannot find 'notAName' in scope\n"
        )

    def test_a_shape_edit_exits_2_naming_the_view(self):
        self.session(READY + REBUILD, saved_before=REBUILD[0])
        code, out = self.wait()
        self.assertEqual(code, 2)
        self.assertIn("rebuild needed: the edit changes what a view is made of or a type's stored properties\n", out)
        self.assertIn("  PraiseLineup.MyPartTiles.body\n", out)

    def test_an_earlier_saves_reload_is_not_this_saves_answer(self):
        # The reload of an earlier save is in the log; this save came after it and nothing has answered it yet.
        self.session(READY + RELOADED, saved_before=RELOADED[-1])
        os.utime(self.source, (RELOADED[-1]["t"] + 1, RELOADED[-1]["t"] + 1))
        code, out = self.wait(timeout=0.3)
        self.assertEqual(code, 3)
        self.assertIn("no reload of MyPartTiles.swift began after its last change", out)

    def test_a_file_missing_from_the_build_times_out_with_a_rebuild_hint(self):
        output = f"\U0001f525 ⚠️ Could not locate command for {self.source}. Try editing a file and rebuilding.\n"
        self.session(READY, output, saved_before=READY[-1])
        code, out = self.wait(timeout=0.3)
        self.assertEqual(code, 3)
        self.assertIn("is not in the last build (a new file?)", out)

    def test_no_session_times_out_saying_how_to_start_one(self):
        self.session([], saved_before={"t": 1796362563.0})
        code, out = self.wait(timeout=0.3)
        self.assertEqual(code, 3)
        self.assertIn("hot_reload.sh start", out)


if __name__ == "__main__":
    unittest.main()
