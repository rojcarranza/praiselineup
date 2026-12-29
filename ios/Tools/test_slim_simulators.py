#!/usr/bin/env python3
"""Tests for slim_simulators.sh: task_simulator.sh turns the iOS services no test needs off before a simulator boots.

Intent, from the owner's ask ("reduce the cpu, memory when testing") and the plan they approved for it: each task simulator runs with
SimSlim's services profile, at one pinned release, set before the simulator's first boot, as a copy does not carry it; the approved
pictures stay on stock simulators.

They run the script as test_task_simulator.py does, with its stand-ins, one for curl and one for the program in the release, so nothing
is downloaded and no real simulator changes. Run with: python3 ios/Tools/test_slim_simulators.py
"""
import hashlib
import io
import json
import os
import shutil
import tarfile
import unittest

from test_task_simulator import BASE_UDID, LIST_WITHOUT, NAME, NEW_UDID, TASK, TOOLS, UDID, TaskWorkingCopy

ROOT = os.path.dirname(os.path.dirname(TOOLS))
LIST_SHUT_DOWN = f"""== Devices ==
-- iOS 27.0 --
    {NAME} ({UDID}) (Shutdown)
"""

# Copies $PL_DOWNLOAD to where -o says, as `curl -fsSL -o <file> <url>` does, or fails as curl does on a missing release.
CURL = """#!/bin/sh
echo "curl $4" >> "$PL_MARKS"
[ -f "$PL_DOWNLOAD" ] || exit 22
cp "$PL_DOWNLOAD" "$3"
"""
# Notes what it was asked, says what SimSlim says, and refuses a simulator that is not shut down, as `simslim on --no-boot` does.
SIMSLIM = """#!/bin/sh
echo "simslim $*" >> "$PL_MARKS"
grep -qF "($2) (Shutdown)" "$PL_LIST" || { echo "simslim: $2 is not shut down" >&2; exit 1; }
[ -f "$5" ] || exit 1
echo "Reconfiguring 155 background services while the simulator is off..."
exit "${PL_SIMSLIM_STATUS:-0}"
"""


class SlimSimulators(TaskWorkingCopy):
    def setUp(self):
        super().setUp()
        checkout = os.path.join(self.tmp.name, "clone")
        self.profile = os.path.join(checkout, "ios", "Tools", "slim_profile.json")
        shutil.copy(os.path.join(TOOLS, "slim_profile.json"), self.profile)
        with open(os.path.join(ROOT, ".simslim.json")) as f:
            self.settings = json.load(f)
        self.settings["checksum"] = "sha256:" + hashlib.sha256(SIMSLIM.encode()).hexdigest()
        with open(os.path.join(checkout, ".simslim.json"), "w") as f:
            json.dump(self.settings, f)
        curl = os.path.join(self.env["PATH"].split(os.pathsep)[0], "curl")
        with open(curl, "w") as f:
            f.write(CURL)
        os.chmod(curl, 0o755)
        self.env["PL_DOWNLOAD"] = os.path.join(self.tmp.name, "release.tar.gz")
        self.env.pop("PL_SIMSLIM_STATUS", None)
        self.releases(SIMSLIM)

    def releases(self, program):
        with tarfile.open(self.env["PL_DOWNLOAD"], "w:gz") as archive:
            entry = tarfile.TarInfo("simslim")
            entry.size = len(program)
            archive.addfile(entry, io.BytesIO(program.encode()))

    def steps(self, *kinds):
        return [line for line in self.changes().splitlines() if line.startswith(kinds)]

    def slimmed(self, udid):
        return f"simslim on {udid} --no-boot --profile {self.profile}"

    def test_a_new_simulator_is_slimmed_after_the_copy_and_before_its_first_boot(self):
        self.reads(LIST_WITHOUT)
        result = self.run_script("up")
        self.assertEqual((result.returncode, result.stdout), (0, f"{NEW_UDID}\n"), result.stderr)
        version = self.settings["simslim"]
        self.assertEqual(self.steps("curl ", "simslim ", "simctl clone ", "simctl boot "), [
            f"simctl boot {BASE_UDID}",
            f"simctl clone {BASE_UDID} {NAME}",
            f"curl https://github.com/MobAI-App/simslim/releases/download/v{version}/simslim-v{version}-macos-arm64.tar.gz",
            self.slimmed(NEW_UDID),
            f"simctl boot {NEW_UDID}",
        ])

    def test_an_older_simulator_is_slimmed_at_its_next_boot_and_a_booted_one_left_alone(self):
        self.reads(LIST_SHUT_DOWN)
        for _ in range(2):
            result = self.run_script("run", "--no-udid", "--", "xcodebuild", "test")
            self.assertEqual(result.returncode, 0, result.stderr)
        # The second run finds it booted.
        self.assertEqual(self.steps("simslim ", "simctl boot "), [self.slimmed(UDID), f"simctl boot {UDID}"])
        self.run_script("down")
        self.run_script("up")
        # The program is downloaded once.
        self.assertEqual(self.steps("curl ", "simslim "), self.steps("curl ")[:1] + [self.slimmed(UDID)] * 2)

    def test_a_stock_simulator_is_one_of_its_own_and_is_never_slimmed(self):
        # With sizes, the run that the Mac's line lets in is the one that makes the simulator.
        for options in ((), ("--processors", "4", "--memory-mib", "4000")):
            with self.subTest(options=options):
                self.reads(LIST_SHUT_DOWN)
                open(self.marks, "w").close()
                result = self.run_script("run", "--stock", *options, "--", "xcodebuild", "-destination", "id={udid}", "test")
                self.assertEqual(result.returncode, 0, result.stderr)
                self.assertIn(f"{NAME} stock", self.steps("simctl clone ")[0])
                self.assertEqual(self.steps("curl ", "simslim "), [])
                self.assertEqual(self.steps("xcodebuild "), [f"xcodebuild -destination id={NEW_UDID} test"])

    def assert_nothing_started(self, result):
        self.assertEqual(result.returncode, 1, result.stderr)
        self.assertIn("nothing was started on it", result.stderr)
        self.assertEqual(self.steps("xcodebuild ", f"simctl boot {UDID}", f"simctl boot {NEW_UDID}"), [])

    def test_a_program_other_than_the_pinned_one_never_runs(self):
        self.releases(SIMSLIM + "# another build\n")
        self.reads(LIST_WITHOUT)
        result = self.run_script("run", "--no-udid", "--", "xcodebuild", "test")
        self.assert_nothing_started(result)
        self.assertIn(f"refusing SimSlim {self.settings['simslim']}", result.stderr)
        self.assertEqual(self.steps("simslim "), [])
        # The copy it made is gone, so the next run makes a new one.
        self.assertEqual(self.steps("simctl delete "), [f"simctl delete {NEW_UDID}"])
        self.assertEqual(os.listdir(os.path.join(self.home, "Library", "Caches", "praiselineup", "simslim")), [])

    def test_a_simulator_that_cannot_be_slimmed_is_not_booted_and_an_older_one_is_kept(self):
        self.reads(LIST_SHUT_DOWN)
        self.env["PL_SIMSLIM_STATUS"] = "1"
        self.assert_nothing_started(self.run_script("run", "--no-udid", "--", "xcodebuild", "test"))
        self.assertEqual(self.steps("simctl delete "), [])
        # It gave its place in the line back, so the next run goes.
        del self.env["PL_SIMSLIM_STATUS"]
        self.assertEqual(self.run_script("run", "--no-udid", "--", "xcodebuild", "test").returncode, 0)

    def test_a_release_that_cannot_be_downloaded_starts_nothing(self):
        self.reads(LIST_SHUT_DOWN)
        os.remove(self.env["PL_DOWNLOAD"])
        result = self.run_script("run", "--no-udid", "--", "xcodebuild", "test")
        self.assert_nothing_started(result)
        self.assertIn("could not download https://github.com/MobAI-App/simslim/", result.stderr)
        self.assertEqual(self.run_script("run", "--stock", "--no-udid", "--", "xcodebuild", "test").returncode, 0)


if __name__ == "__main__":
    unittest.main()
