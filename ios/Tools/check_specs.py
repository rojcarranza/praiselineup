#!/usr/bin/env python3
"""Check run by hand (docs/CI-CD.md): every TLA+ spec in docs/state-machines and proofs/tla still gives the answer its settings file names (issue #1267).

Each `<Spec>-<run>.cfg` is one run of the model checker TLC on `<Spec>.tla`, and its first line says what the run must answer:
- `\\* expect: holds`: every rule the file lists holds in every order of events within its bounds;
- `\\* expect: violates <Rule>`: that rule is broken, as in the app of today (`today-*`) or with a guard taken out on purpose (`broken-*`);
- `\\* expect: reaches <NotThis>`: the good outcome can happen, shown by TLC breaking the rule that says it never does.
Any other answer fails, and so does no answer: a run TLC did not finish, an answer this script cannot read, a file with no expect line, or a
spec with no run at all. After a change to code a spec covers, change the spec too and run this again.

  check_specs.py                      run them all
  check_specs.py SongSync SetlistSync     run these specs' files
  check_specs.py SongSync-planned         run this one file
  --out <folder>    keep each run's whole output there, the failing order of a broken rule among it
  --jobs <n>        how many runs go at once (4)
A spec that states a rule of docs/ARCHITECTURE.md lives in proofs/tla, where `scripts/proofs.sh` runs that rule's own two files, `R13.cfg` and
`R13.broken.cfg`, on each push; those files are not this script's.
Needs Java 11 or later. TLC comes from its release once, into ~/Library/Caches/praiselineup/tla, and is refused when its SHA-256 differs.
"""

import argparse
import concurrent.futures
import glob
import hashlib
import os
import re
import shutil
import subprocess
import sys
import tempfile
import time
import urllib.request

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
FOLDERS = [os.path.join(ROOT, "docs", "state-machines"), os.path.join(ROOT, "proofs", "tla")]
# Not the newer v1.8.0: upstream uploads that release's files again under the same tag, so a hash of one stops matching.
VERSION = "1.7.4"
URL = f"https://github.com/tlaplus/tlaplus/releases/download/v{VERSION}/tla2tools.jar"
SHA256 = "936a262061c914694dfd669a543be24573c45d5aa0ff20a8b96b23d01e050e88"
CACHE = os.path.expanduser("~/Library/Caches/praiselineup/tla")
# The two largest runs, both of AddSongIntake, take about 12 minutes each on a quiet 12-core Mac, and SetlistSync's largest 12 to 17 on a busy one.
# A busy Mac can push one past this limit, so run a stopped run again on a quiet one; one that passes it there has grown past a check by hand.
LIMIT_SECONDS = 1200

RULE = re.compile(r"R\d+(\.broken)?")
EXPECT = re.compile(r"\\\* expect: (holds|(?:violates|reaches) \w+)\s*$")
BROKEN = re.compile(r"^Error: (?:Invariant|Action property) (\w+) is violated\.", re.M)
NEVER = re.compile(r"^Error: Temporal properties were violated\.", re.M)
SECTIONS = {"SPECIFICATION", "INIT", "NEXT", "CONSTANT", "CONSTANTS", "INVARIANT", "INVARIANTS", "PROPERTY", "PROPERTIES", "CONSTRAINT",
            "CONSTRAINTS", "ACTION_CONSTRAINT", "ACTION_CONSTRAINTS", "SYMMETRY", "VIEW", "ALIAS", "POSTCONDITION", "CHECK_DEADLOCK"}
COUNTED = re.compile(r"^(\d+) states generated, (\d+) distinct states found, (\d+) states left on queue\.", re.M)
COMPLETED = "Model checking completed. No error has been found."


def expected(cfg_text):
    """What the settings file says its run answers, or None when its first line does not say."""
    match = EXPECT.match(cfg_text.split("\n", 1)[0])
    return match.group(1) if match else None


def properties(cfg_text):
    """The temporal rules the settings file lists."""
    names, inside = [], False
    for word in re.sub(r"\\\*.*", "", cfg_text).split():
        if word in SECTIONS:
            inside = word in ("PROPERTY", "PROPERTIES")
        elif inside:
            names.append(word)
    return names


def answer(status, output, temporal):
    """What TLC answered, as (words, distinct states): "holds", "violates <Rule>", or None when the output gives no answer to trust."""
    counted = COUNTED.findall(output)
    states = int(counted[-1][1]) if counted else 0
    broken = BROKEN.search(output)
    if broken:
        return f"violates {broken.group(1)}", states
    # TLC 1.7.4 does not say which temporal rule broke, so the name is certain only when the file lists a single one.
    if NEVER.search(output) and len(temporal) == 1:
        return f"violates {temporal[0]}", states
    # An answer that all rules hold counts only when TLC says it finished, with no order left to look at.
    if status == 0 and COMPLETED in output and states > 1 and counted[-1][2] == "0":
        return "holds", states
    return None, states


def matches(want, got):
    return got is not None and got == want.replace("reaches ", "violates ")


def digest(path):
    with open(path, "rb") as fh:
        return hashlib.sha256(fh.read()).hexdigest()


def tlc():
    """The pinned TLC, downloaded once. Parallel runs share the folder, so a file is moved into place only whole and checked."""
    jar = os.path.join(CACHE, f"tla2tools-{VERSION}.jar")
    if os.path.exists(jar) and digest(jar) == SHA256:
        return jar
    os.makedirs(CACHE, exist_ok=True)
    handle, part = tempfile.mkstemp(dir=CACHE, prefix="download.")
    try:
        with os.fdopen(handle, "wb") as out, urllib.request.urlopen(URL, timeout=120) as answer_:
            shutil.copyfileobj(answer_, out)
        if digest(part) != SHA256:
            raise SystemExit(f"check_specs: {URL} is not the file this script pins ({SHA256}); nothing was run")
        os.replace(part, jar)
    finally:
        if os.path.exists(part):
            os.remove(part)
    return jar


def run(jar, name, folder):
    """TLC on one settings file: its exit status and whole output. A folder of its own holds TLC's working files, so runs do not meet."""
    with tempfile.TemporaryDirectory(prefix="pl-tlc-") as work:
        command = ["java", "-XX:+UseParallelGC", "-Xmx3g", f"-Djava.io.tmpdir={work}", "-cp", jar, "tlc2.TLC", "-workers", "1",
                   # A spec that has reached its bounds has no next step, which is not a fault.
                   "-deadlock", "-metadir", work, "-config", f"{name}.cfg", f"{name.split('-')[0]}.tla"]
        try:
            done = subprocess.run(command, cwd=folder, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, timeout=LIMIT_SECONDS,
                                  check=False)
        except subprocess.TimeoutExpired:
            return None, f"stopped after {LIMIT_SECONDS} seconds"
    return done.returncode, done.stdout


def names_in(folders, asked):
    """The runs asked for, each as (folder, name), and what is wrong with the folders: a spec with no run, a run with no spec, a name in both, or
    a name that fits nothing."""
    specs, runs, problems = {}, [], []
    for folder in folders:
        here = {os.path.basename(p)[:-4] for p in glob.glob(os.path.join(folder, "*.tla"))}
        names = sorted(n for n in (os.path.basename(p)[:-4] for p in glob.glob(os.path.join(folder, "*.cfg"))) if not RULE.fullmatch(n))
        problems += [f"{spec}.tla has no settings file, so nothing checks it" for spec in sorted(here - {n.split("-")[0] for n in names})]
        problems += [f"{n}.cfg names no spec beside it" for n in names if n.split("-")[0] not in here]
        problems += [f"{spec}.tla is in two folders" for spec in sorted(here & specs.keys())]
        if not here:
            problems.append(f"no spec in {folder}")
        specs.update(dict.fromkeys(here, folder))
        runs += [(folder, n) for n in names if n.split("-")[0] in here]
    if asked:
        known = {n for _, n in runs} | specs.keys()
        problems += [f"no spec or run is called {a}" for a in asked if a not in known]
        runs = [(folder, n) for folder, n in runs if n in asked or n.split("-")[0] in asked]
    return runs, problems


def check(name, runner, folder, out=None):
    """One run as (passed, the line to print)."""
    with open(os.path.join(folder, f"{name}.cfg"), encoding="utf-8") as fh:
        cfg_text = fh.read()
    want = expected(cfg_text)
    if want is None:
        return False, f"{name}.cfg: the first line is not `\\* expect: holds`, `violates <Rule>` or `reaches <Rule>`"
    started = time.monotonic()
    status, output = runner(name)
    if out:
        with open(os.path.join(out, f"{name}.txt"), "w", encoding="utf-8") as fh:
            fh.write(output)
    got, states = answer(status, output, properties(cfg_text))
    if matches(want, got):
        return True, f"ok    {name}: {want} ({states:,} states, {time.monotonic() - started:.0f} s)"
    if got is None:
        tail = "\n".join("        " + line for line in output.strip().split("\n")[-8:])
        return False, f"FAIL  {name}: wants `{want}` and got no answer (exit {status})\n{tail}"
    return False, f"FAIL  {name}: wants `{want}` and got `{got}`"


def main(arguments):
    parser = argparse.ArgumentParser(description="Reruns the TLA+ specs in docs/state-machines and proofs/tla.")
    parser.add_argument("names", nargs="*")
    parser.add_argument("--out")
    parser.add_argument("--jobs", type=int, default=4)
    asked = parser.parse_args(arguments)
    runs, problems = names_in(FOLDERS, asked.names)
    if not shutil.which("java") or subprocess.run(["java", "-version"], capture_output=True, check=False).returncode:
        raise SystemExit("check_specs: no Java on this Mac's PATH; TLC needs Java 11 or later")
    jar = tlc()
    if asked.out:
        os.makedirs(asked.out, exist_ok=True)
    failed = len(problems)
    for problem in problems:
        print(f"FAIL  {problem}")
    with concurrent.futures.ThreadPoolExecutor(asked.jobs) as pool:
        for passed, line in pool.map(lambda r: check(r[1], lambda n: run(jar, n, r[0]), r[0], out=asked.out), runs):
            print(line, flush=True)
            failed += not passed
    print(f"{len(runs)} runs of TLC {VERSION}, {failed} failed")
    return 1 if failed or not runs else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
