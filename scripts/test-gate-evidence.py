#!/usr/bin/env python3
"""Test that the no-mistakes gate puts none of its test pictures on a pull request (issue #375).

Why this test exists: on one pull request the gate's test agent photographed an imported song's
check page, which shows the song's lyrics, and wrote in the picture's caption that it must stay
local. The PR step uploaded it to GitHub and embedded it in the description anyway. With
test.evidence.attach_media on, no-mistakes uploads every image or video the test step lists and
reads no caption, and for GitHub it is on unless the repository's .no-mistakes.yaml turns it off.
test.evidence.store_in_repo would publish the whole evidence folder to a branch of the repository.

no-mistakes reads both settings from the pushed branch's .no-mistakes.yaml, so a branch could turn
them back on; the gate's test step runs this file on that branch. The file is read as YAML, the
way no-mistakes reads it, so only test.evidence counts. An unset attach_media means on. An unset
store_in_repo comes from the Mac's own no-mistakes config, so the file must set it off itself.
macOS's Ruby parses the YAML, since Python has no YAML reader built in.
Run with: python3 scripts/test-gate-evidence.py
"""

import json
import os
import shutil
import subprocess
import unittest

REPO = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
CONFIG = os.path.join(REPO, ".no-mistakes.yaml")


def load(path):
    """The file's YAML as plain values."""
    ruby = shutil.which("ruby") or "/usr/bin/ruby"
    out = subprocess.run(
        [ruby, "-ryaml", "-rjson", "-e", "print JSON.generate(YAML.safe_load(File.read(ARGV[0])))", path],
        capture_output=True, text=True, check=True)
    return json.loads(out.stdout)


class GatePublishesNoPictures(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        test = load(CONFIG).get("test") or {}
        cls.evidence = test.get("evidence") or {}

    def test_uploads_no_picture_or_video_to_the_pull_request(self):
        # Unset, no-mistakes uploads them on GitHub (its reference for test.evidence.attach_media).
        self.assertIs(self.evidence.get("attach_media", True), False,
                      "test.evidence.attach_media must be false: the PR step would upload every test picture")

    def test_publishes_no_evidence_branch(self):
        self.assertIs(self.evidence.get("store_in_repo"), False,
                      "test.evidence.store_in_repo must be set to false: the PR step would push every test picture "
                      "to an evidence branch")


if __name__ == "__main__":
    unittest.main()
