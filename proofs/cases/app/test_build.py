#!/usr/bin/env python3
"""Checks the kept proof builds (build.sh, folder.py, mirror.py): python3 proofs/cases/app/test_build.py. It needs no Swift.

The rules, 1, 3 and 4 from the ask that added the kept build (keep the app's proof build between pushes), 2 and 5 from the one that
gave each check its own (two checks at once must not make each other build again):
1. Whatever the kept copy held before, it holds exactly the files of the commit being judged, and an unchanged file is left alone.
2. A check that runs keeps one build folder until it ends, no other check takes it meanwhile, and no more than three are kept.
3. Another tool version, a missing folder or a folder that may not be written builds from nothing.
4. The rules' scripts do not queue for Swift: one build serves them all, and only while the copy holds what was built.
5. The next check of a branch gets the folder that holds its build, when that is free.
Rule 1 runs every ordered pair of the trees below. Rule 2 has a spec, docs/state-machines/ProofBuilds.tla: Folders plays the orders that
break it there, and a seeded order of many steps, with real processes.
Swift is a stand-in here: it writes down what it was asked and "builds" a program that holds the source it was given.
"""

import fcntl
import itertools
import os
import random
import shutil
import signal
import stat
import subprocess
import tempfile
import unittest
from pathlib import Path

import folder as folders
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


class Case(unittest.TestCase):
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
        for script in ("build.sh", "folder.py", "mirror.py", "settings-in-memory.sh"):
            shutil.copy(HERE / script, app / script)
        (app / "main.swift").write_text(source)
        return app

    def start(self, app, name="Cases", **env):
        out = Path(tempfile.mkdtemp(dir=self.folder))
        process = subprocess.Popen(["sh", str(app / "build.sh"), name, str(out)], env=dict(self.env, **env),
                                   stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True)
        return process, out / name

    def asked(self):
        """The builds Swift was asked for since the log was last removed."""
        log = self.folder / "log"
        lines = log.read_text().splitlines() if log.exists() else []
        return [line.removeprefix("start ") for line in lines if line.startswith("start ")]

    def kept_folders(self):
        return sorted(path.name for path in self.folder.glob("kept*"))


class Build(Case):
    def build(self, app, name="Cases", **env):
        """The program's content, or None when the build was refused, and the builds Swift was asked for."""
        log = self.folder / "log"
        log.unlink(missing_ok=True)
        process, program = self.start(app, name, **env)
        process.communicate()
        return (program.read_text() if process.returncode == 0 else None), self.asked()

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

    def test_a_checkout_that_may_not_be_written_uses_the_kept_folder(self):
        app = self.checkout("one", "first")
        app.chmod(stat.S_IRUSR | stat.S_IXUSR)
        self.addCleanup(app.chmod, 0o755)
        self.assertEqual(self.build(app), ("first", [f"from nothing {self.kept}/build"]))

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
                for n in chosen:
                    (apps[n] / "main.swift").write_text(f"source {n} in round {round_}")
                running = [(n, *self.start(apps[n], FAKE_SECONDS=seconds)) for n in chosen]
                for n, process, program in running:
                    process.communicate()
                    self.assertEqual((process.returncode, program.read_text()), (0, f"source {n} in round {round_}"))
                lines = (self.folder / "log").read_text().splitlines()
                for place in {line.split()[-1] for line in lines}:
                    here = [line.split()[0] for line in lines if line.endswith(f" {place}")]
                    self.assertEqual(here, ["start", "end"] * (len(here) // 2), f"two builds ran at once in {place}")
                self.assertLessEqual(len(self.kept_folders()), 3)


# Stands in for scripts/proofs.sh, by its name: each line it reads names programs whose scripts it runs at the same time, each in a
# shell of its own as there. It answers once they have ended, and ends with its input.
PROOFS = """while read -r names; do
  for name in $names; do
    (program=$(sh "$APP/build.sh" "$name" "$OUT" 2>>"$OUT/errors"); echo "$?" >"$OUT/$name.status") &
  done
  wait
  echo done
done
"""


class Folders(Case):
    def check(self, name, source):
        """Starts a check that stays running, of a new checkout that holds this source."""
        app = self.checkout(name, source)
        script = self.folder / name / "scripts/proofs.sh"
        script.parent.mkdir()
        script.write_text(PROOFS)
        out = Path(tempfile.mkdtemp(dir=self.folder))
        process = subprocess.Popen(["sh", str(script)], env=dict(self.env, APP=str(app), OUT=str(out)), stdin=subprocess.PIPE,
                                   stdout=subprocess.PIPE, text=True)
        process.out, process.source, process.app = out, source, app
        self.addCleanup(self.end, process)
        return process

    def end(self, check):
        if not check.stdin.closed:
            check.stdin.close()
            check.wait()
            check.stdout.close()

    def kill(self, check):
        check.send_signal(signal.SIGKILL)
        self.end(check)

    def scripts(self, check, *names):
        """Runs these scripts of the check at once and returns the builds they asked Swift for."""
        (self.folder / "log").unlink(missing_ok=True)
        check.stdin.write(" ".join(names) + "\n")
        check.stdin.flush()
        self.assertEqual(check.stdout.readline(), "done\n")
        for name in names:
            self.assertEqual((check.out / f"{name}.status").read_text(), "0\n", (check.out / "errors").read_text())
            self.assertEqual((check.out / name).read_text(), check.source)
        return self.asked()

    def test_two_checks_in_turn_build_once_each(self):
        one, two = self.check("one", "first"), self.check("two", "second")
        self.assertEqual(self.scripts(one, "Cases"), [f"from nothing {self.kept}/build"])
        self.assertEqual(self.scripts(two, "Cases"), [f"from nothing {self.kept}-2/build"])
        for check in (one, two, one, two):
            self.assertEqual(self.scripts(check, "Other"), [])

    def test_scripts_of_one_check_at_once_share_a_folder(self):
        self.assertEqual(self.scripts(self.check("one", "first"), "Cases", "Other"), [f"from nothing {self.kept}/build"])
        self.assertEqual(self.kept_folders(), ["kept"])

    def test_a_fourth_check_builds_in_its_checkout_to_its_end(self):
        checks = [self.check(f"check{n}", f"source {n}") for n in range(4)]
        for check in checks[:3]:
            self.scripts(check, "Cases")
        its_own = f"{checks[3].app}/.build"
        self.assertEqual(self.scripts(checks[3], "Cases"), [f"from nothing {its_own}"])
        self.end(checks[1])
        self.assertEqual(self.scripts(checks[3], "Other"), [f"again {its_own}"])
        # The next check has the folder of the one that ended.
        self.assertEqual(self.scripts(self.check("next", "new"), "Cases"), [f"again {self.kept}-2/build"])
        self.assertEqual(self.kept_folders(), ["kept", "kept-2", "kept-3"])

    def test_the_folder_of_a_killed_check_is_used_again(self):
        one = self.check("one", "first")
        self.scripts(one, "Cases")
        self.kill(one)
        self.assertEqual(self.scripts(self.check("two", "second"), "Cases"), [f"again {self.kept}/build"])

    def test_a_folder_whose_owner_id_went_to_another_person_is_used_again(self):
        one = self.check("one", "first")
        self.scripts(one, "Cases")
        self.end(one)
        # Process 1 is root's, and macOS hides when it started.
        (self.kept / "owner").write_text("1 1798554854.693752\n")
        self.assertEqual(self.scripts(self.check("two", "second"), "Cases"), [f"again {self.kept}/build"])

    def test_a_folder_a_leftover_program_builds_in_is_not_taken(self):
        one = self.check("one", "first")
        self.scripts(one, "Cases")
        self.kill(one)
        with open(self.kept / "lock", "r+", encoding="utf-8") as lock:
            fcntl.flock(lock, fcntl.LOCK_EX)
            # Asked directly, since a script given this folder would wait 15 minutes for the lock.
            two = self.checkout("two", "second")
            given = subprocess.run(["python3", str(two / "folder.py"), str(self.kept), str(two / "note"), str(os.getpid())], check=True,
                                   capture_output=True, text=True)
        self.assertEqual(given.stdout.split()[-1], f"{self.kept}-2")

    def test_a_leftover_script_leaves_the_folder_another_check_got(self):
        one = self.check("one", "first")
        self.scripts(one, "Cases")
        before = (self.kept / "owner").read_text().strip()
        self.kill(one)
        self.scripts(self.check("two", "second"), "Cases")
        held = files(self.kept / "src")
        late = subprocess.run(["sh", str(one.app / "build.sh"), "--kept", str(self.kept), "Cases", str(one.out), before], env=self.env,
                              check=False)
        self.assertEqual((late.returncode, files(self.kept / "src")), (75, held))

    def test_the_next_check_of_a_branch_gets_the_folder_with_its_build(self):
        one, two = self.check("one", "first"), self.check("two", "second")
        self.scripts(one, "Cases")
        self.scripts(two, "Cases")
        self.end(one)
        self.end(two)
        # The first folder comes first and the second was used last, so neither of those choices gives both branches their own.
        self.assertEqual(self.scripts(self.check("two again", "second"), "Cases"), [])
        self.assertEqual(self.scripts(self.check("one again", "first"), "Cases"), [])

    def test_no_order_of_steps_breaks_the_rules(self):
        chance = random.Random(SEED)
        running, places, count = [], {}, 0
        for step in range(70):
            move = chance.choice(["start", "script", "script", "script", "end", "kill"])
            with self.subTest(step=step, move=move, running=len(running)):
                if move == "start" and len(running) < 5:
                    count += 1
                    # A few sources, so a check also meets a folder that holds what it needs.
                    running.append(self.check(f"check{count}", f"source {chance.randrange(4)}"))
                elif running and move == "script":
                    check = chance.choice(running)
                    new = check.pid not in places
                    asked = self.scripts(check, *chance.choice([["Cases"], ["Other"], ["Cases", "Other"]]))
                    owned = [path for path in self.folder.glob("kept*") if (path / "owner").read_text().startswith(f"{check.pid} ")]
                    place = str(owned[0]) if owned else str(check.app)
                    self.assertEqual(places.setdefault(check.pid, place), place, "the check moved")
                    others = [places[other.pid] for other in running if other is not check and other.pid in places]
                    self.assertNotIn(place, others, "two checks have one folder")
                    if owned:
                        self.assertLessEqual(len(asked), 1 if new else 0, "a check built again")
                    else:
                        self.assertEqual(len({other for other in others if "kept" in other}) if new else 3, 3, "a folder was free")
                elif running and move in ("end", "kill"):
                    check = running.pop(chance.randrange(len(running)))
                    (self.end if move == "end" else self.kill)(check)
                    places.pop(check.pid, None)
                self.assertLessEqual(len(self.kept_folders()), 3)
        self.assertGreater(count, 6)

    def test_only_the_check_itself_is_the_check(self):
        for words, expected in {
            "sh scripts/proofs.sh": True, "/bin/sh -eu /tmp/check/proofs.sh R1": True, "sh -c scripts/proofs.sh": False,
            "sh -ec scripts/proofs.sh": False, "sh proofs/cases/R1.sh proofs.sh": False, "vim scripts/proofs.sh": False, "": False,
        }.items():
            with self.subTest(words=words):
                self.assertEqual(folders.runs_the_check(words.split()), expected)


if __name__ == "__main__":
    unittest.main()
