#!/usr/bin/env python3
"""Checks the kept proof build (build.sh, mirror.py): python3 proofs/cases/app/test_build.py. It needs no Swift.

The rules, from the ask that added the kept build (keep the app's proof build between pushes):
1. Whatever the kept copy held before, it holds exactly the files of the commit being judged, and an unchanged file is left alone.
2. Two checks at once never share a build.
3. Another tool version, a missing folder or a folder that may not be written builds from nothing.
4. The rules' scripts do not queue for Swift: one build serves them all, and only while the copy holds what was built.
Rule 1 runs every ordered pair of the trees below. Rule 2 is tried on seeded rounds of checks started together.
Swift is a stand-in here: it writes down what it was asked and "builds" a program that holds the source it was given.
"""

import itertools
import os
import random
import shutil
import stat
import subprocess
import tempfile
import unittest
from pathlib import Path

import mirror

HERE = Path(__file__).resolve().parent
SEED = 20261227
# What `swift --version` printed where this was written.
VERSION = "swift-driver version: 1.168.6 Apple Swift version 6.4.4 (swiftlang-6.4.4.3.6 clang-2100.5.3.3)"

# Each tree is path -> content; "->x" is a link to x, a file outside the copied folders.
S = "ios/Packages/Domain/Sources"
TREES = {
    "empty": {},
    "one file": {f"{S}/Sync": "one"},
    "the file edited, same length": {f"{S}/Sync": "two"},
    "the file renamed": {f"{S}/Store": "one"},
    "renamed in case alone": {f"{S}/sync": "one"},
    "file became folder": {f"{S}/Sync/Engine.swift": "one"},
    "folder in another case": {f"{S}/sync/Engine.swift": "one"},
    "two files in a folder": {f"{S}/Sync/Engine.swift": "one", f"{S}/Sync/Ink.swift": "two"},
    "one of them edited": {f"{S}/Sync/Engine.swift": "one", f"{S}/Sync/Ink.swift": "new"},
    "moved between folders": {f"{S}/Store/Engine.swift": "one", f"{S}/Sync/Ink.swift": "two"},
    "linked file": {"proofs/cases/app/Sources/Session.swift": "->Session.swift=one"},
    "linked file edited": {"proofs/cases/app/Sources/Session.swift": "->Session.swift=two"},
    "linked folder": {"proofs/cases/app/Sources/Sync": "->Sync/Engine.swift=one"},
    "file where the folder link was": {"proofs/cases/app/Sources/Sync": "one"},
}


def write(checkout, tree):
    shutil.rmtree(checkout, ignore_errors=True)
    for part in mirror.PARTS:
        (checkout / part).mkdir(parents=True)
    for path, content in tree.items():
        file = checkout / path
        file.parent.mkdir(parents=True, exist_ok=True)
        if content.startswith("->"):
            target, _, text = content[2:].partition("=")
            app = checkout / "app" / target
            app.parent.mkdir(parents=True, exist_ok=True)
            app.write_text(text)
            file.symlink_to(checkout / "app" / Path(target).parts[0])
        else:
            file.write_text(content)


def files(copy):
    """The copy as path -> (content, when it was written). A link in it counts as a fault."""
    found = {}
    for folder, folders, names in os.walk(copy):
        for name in folders + names:
            assert not os.path.islink(os.path.join(folder, name)), f"{name} is a link"
        if not folders and not names and folder != str(copy):
            found[os.path.relpath(folder, copy)] = ("empty folder", 0)
        for name in names:
            path = Path(folder, name)
            found[str(path.relative_to(copy))] = (path.read_text(), path.stat().st_mtime_ns)
    return found


def expected(tree):
    """What the copy of a tree holds: a linked folder by the file inside it."""
    out = {}
    for path, content in tree.items():
        if content.startswith("->"):
            target, _, text = content[2:].partition("=")
            out["/".join([path, *Path(target).parts[1:]])] = text
        else:
            out[path] = content
    return out


class Copy(unittest.TestCase):
    def test_every_pair_of_trees_leaves_exactly_the_second(self):
        with tempfile.TemporaryDirectory() as folder:
            checkout, copy, stamp = Path(folder, "checkout"), Path(folder, "copy"), Path(folder, "built")
            for (before, first), (after, second) in itertools.product(TREES.items(), repeat=2):
                with self.subTest(before=before, after=after):
                    shutil.rmtree(copy, ignore_errors=True)
                    write(checkout, first)
                    mirror.mirror(str(checkout), str(copy), str(stamp))
                    held = files(copy)
                    stamp.touch()
                    write(checkout, second)
                    mirror.mirror(str(checkout), str(copy), str(stamp))
                    self.assertEqual(stamp.exists(), expected(first) == expected(second), "the stamp outlived a change")
                    now = files(copy)
                    self.assertEqual({path: text for path, (text, _) in now.items()}, expected(second))
                    for path, (text, time) in now.items():
                        if path in held and held[path][0] == text:
                            self.assertEqual(time, held[path][1], f"{path} did not change and was written again")

    def test_a_link_to_nothing_is_an_error(self):
        with tempfile.TemporaryDirectory() as folder:
            checkout = Path(folder, "checkout")
            write(checkout, {})
            (checkout / "proofs/cases/app/Session.swift").symlink_to(checkout / "gone.swift")
            with self.assertRaises(OSError):
                mirror.mirror(str(checkout), str(Path(folder, "copy")), str(Path(folder, "built")))


SWIFT = """#!/bin/sh
[ "$1" != --version ] || { echo "$FAKE_VERSION"; exit 0; }
shift
while [ $# -gt 0 ]; do
  case "$1" in
    --package-path) package=$2; shift ;;
    --scratch-path) scratch=$2; shift ;;
    --product) product=$2; shift ;;
    --show-bin-path) echo "$scratch/debug"; exit 0 ;;
  esac
  shift
done
# The package makes the programs its products file names, else Cases and Other. Swift refuses a --product it does not make, builds
# every one with no --product, and leaves the program of one the package dropped where it is.
made=$(cat "$package/products" 2>/dev/null || echo Cases Other)
[ -z "$product" ] || case " $made " in *" $product "*) ;; *) echo "error: no product named $product"; exit 1 ;; esac
programs=${product:-$made}
if [ -f "$scratch/built-before" ]; then how=again; else how="from nothing"; fi
echo "start $how $scratch" >>"$FAKE_LOG"
sleep "${FAKE_SECONDS:-0}"
mkdir -p "$scratch/debug"
touch "$scratch/built-before"
echo "end $how $scratch" >>"$FAKE_LOG"
# A broken build folder fails whatever the source is, a broken source fails wherever it is built, and one with "Other fails"
# fails only the builds that include Other.
[ ! -f "$scratch/broken" ] && ! grep -q broken "$package/main.swift" || { echo "error: broken" ; exit 1; }
case "$programs" in *Other*) ! grep -q "Other fails" "$package/main.swift" || { echo "error: Other" ; exit 1; } ;; esac
for program in $programs; do cp "$package/main.swift" "$scratch/debug/$program" && chmod +x "$scratch/debug/$program"; done
"""


class Build(unittest.TestCase):
    def setUp(self):
        self.folder = Path(tempfile.mkdtemp()).resolve()
        self.addCleanup(shutil.rmtree, self.folder)
        self.kept = self.folder / "kept"
        tools = self.folder / "tools"
        tools.mkdir()
        for name, body in (("swift", SWIFT), ("xcrun", "#!/bin/sh\necho 27.0\n")):
            (tools / name).write_text(body)
            (tools / name).chmod(0o755)
        self.env = dict(os.environ, PATH=f"{tools}:{os.environ['PATH']}", PL_PROOF_BUILD=str(self.kept),
                        FAKE_VERSION=VERSION, FAKE_LOG=str(self.folder / "log"))

    def checkout(self, name, source):
        app = self.folder / name / "proofs/cases/app"
        app.mkdir(parents=True)
        (self.folder / name / "ios/Packages").mkdir(parents=True)
        for script in ("build.sh", "mirror.py"):
            shutil.copy(HERE / script, app / script)
        (app / "main.swift").write_text(source)
        return app

    def start(self, app, name="Cases", **env):
        out = Path(tempfile.mkdtemp(dir=self.folder))
        process = subprocess.Popen(["sh", str(app / "build.sh"), name, str(out)], env=dict(self.env, **env),
                                   stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True)
        return process, out / name

    def build(self, app, name="Cases", **env):
        """The program's content, or None when the build was refused, and the builds Swift was asked for."""
        log = self.folder / "log"
        log.unlink(missing_ok=True)
        process, program = self.start(app, name, **env)
        process.communicate()
        lines = log.read_text().splitlines() if log.exists() else []
        asked = [line.removeprefix("start ") for line in lines if line.startswith("start ")]
        return (program.read_text() if process.returncode == 0 else None), asked

    def test_a_new_checkout_builds_again_in_the_kept_folder(self):
        # The first check finds no kept folder, so it builds from nothing.
        self.assertEqual(self.build(self.checkout("one", "first")), ("first", [f"from nothing {self.kept}/build"]))
        self.assertEqual(self.build(self.checkout("two", "second")), ("second", [f"again {self.kept}/build"]))

    def test_the_next_script_takes_its_program_without_asking_swift(self):
        self.build(self.checkout("one", "first"))
        self.assertEqual(self.build(self.checkout("two", "first"), "Other"), ("first", []))

    def test_a_program_that_does_not_build_refuses_only_its_own_scripts(self):
        app = self.checkout("one", "Other fails")
        self.assertEqual(self.build(app)[0], "Other fails")
        self.assertIsNone(self.build(app, "Other")[0])
        # The same when the checkout itself is built.
        self.assertEqual(self.build(app, NEW_PROJECT_FRESH="1")[0], "Other fails")
        self.assertTrue((self.kept / "build/built-before").exists())

    def test_a_program_the_package_dropped_is_refused(self):
        self.build(self.checkout("one", "first"))
        app = self.checkout("two", "second")
        (app / "products").write_text("Cases")
        self.assertIsNone(self.build(app, "Other")[0])
        # Again, now that a build of this package is on record.
        self.assertEqual(self.build(app)[0], "second")
        self.assertIsNone(self.build(app, "Other")[0])

    def test_another_tool_version_builds_from_nothing(self):
        app = self.checkout("one", "first")
        self.build(app)
        newer = VERSION.replace("6.4.4", "6.5")
        self.assertEqual(self.build(app, FAKE_VERSION=newer)[1], [f"from nothing {self.kept}/build"])

    def test_a_fresh_run_reuses_nothing(self):
        self.build(self.checkout("one", "first"))
        app = self.checkout("two", "first")
        self.assertEqual(self.build(app, NEW_PROJECT_FRESH="1"), ("first", [f"from nothing {app}/.build"]))

    def test_a_folder_that_may_not_be_written_is_not_used(self):
        app = self.checkout("one", "first")
        self.kept.mkdir()
        self.kept.chmod(stat.S_IRUSR | stat.S_IXUSR)
        self.addCleanup(self.kept.chmod, 0o755)
        self.assertEqual(self.build(app), ("first", [f"from nothing {app}/.build"]))

    def test_broken_code_is_refused_and_the_kept_build_stays(self):
        self.build(self.checkout("one", "first"))
        program, asked = self.build(self.checkout("two", "broken"))
        self.assertIsNone(program)
        # All the programs, then the one asked for, in the kept folder; then that one in the checkout.
        self.assertEqual(asked, [f"again {self.kept}/build"] * 2 + [f"from nothing {self.folder}/two/proofs/cases/app/.build"])
        self.assertTrue((self.kept / "build/built-before").exists())

    def test_a_kept_build_that_fails_alone_is_dropped(self):
        self.build(self.checkout("one", "first"))
        (self.kept / "build/broken").touch()
        self.assertEqual(self.build(self.checkout("two", "second"))[0], "second")
        self.assertFalse((self.kept / "build").exists())

    def test_checks_started_together_each_build_their_own_source(self):
        chance = random.Random(SEED)
        apps = [self.checkout(f"check{n}", f"source {n}") for n in range(4)]
        for round_ in range(12):
            chosen = chance.sample(range(4), chance.randint(2, 4))
            seconds = str(chance.choice([0.05, 0.1, 0.2]))
            with self.subTest(round=round_, checks=chosen, seconds=seconds):
                (self.folder / "log").unlink(missing_ok=True)
                running = [(n, *self.start(apps[n], FAKE_SECONDS=seconds)) for n in chosen]
                for n, process, program in running:
                    process.communicate()
                    self.assertEqual((process.returncode, program.read_text()), (0, f"source {n}"))
                lines = (self.folder / "log").read_text().splitlines()
                self.assertEqual([line.split()[0] for line in lines], ["start", "end"] * (len(lines) // 2), "two builds ran at once")


if __name__ == "__main__":
    unittest.main()
