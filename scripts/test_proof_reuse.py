#!/usr/bin/env python3
"""Every Lean proof can be reused: scripts/proofs.sh finds nothing in its files that makes the proof run on each push.

Why this test exists: four proofs ran on every push for days, since a comment held the word import, or a file the proof reads held a program
(issue #1752). The check still passes then, and says so only at the end of the rule's own line, so nobody saw it.
It asks the script's own function, on the files as they are here, and runs no Lean.
Run with: python3 scripts/test_proof_reuse.py
"""

import glob
import os
import re
import subprocess
import tempfile
import unittest

REPO = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))


class ProofReuse(unittest.TestCase):
    def test_every_lean_proof_can_be_reused(self):
        with open(os.path.join(REPO, "scripts", "proofs.sh"), encoding="utf-8") as fh:
            function = re.search(r"^lean_files\(\) \{.*?^\}$", fh.read(), re.M | re.S)
        self.assertIsNotNone(function, "scripts/proofs.sh has no function lean_files")
        rules = sorted(os.path.basename(path)[:-5] for path in glob.glob(os.path.join(REPO, "proofs", "Rules", "R[0-9]*.lean")))
        self.assertTrue(rules)
        for rule in rules:
            with self.subTest(rule), tempfile.TemporaryDirectory() as folder:
                asked = subprocess.run(["sh", "-euc", function.group() + '\nlean_files "$1" "$2"\nprintf %s "$doubt"', "sh", rule, folder],
                                       cwd=REPO, capture_output=True, text=True, check=True)
                self.assertEqual(asked.stdout, "", f"{rule}'s proof runs on each push")


if __name__ == "__main__":
    unittest.main()
