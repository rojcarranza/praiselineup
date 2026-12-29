#!/usr/bin/env python3
"""Plays a rule's orders of events in the spec and on the app's own code, and fails where the two differ after any step.

  replay.py R7                       the orders in proofs/cases/R7.txt; the first has to break the rule in R7.broken.cfg's setup
  replay.py --random 40 --seed 7     prints orders TLC picks at random from the spec, to add to such a file

The spec (proofs/tla/FollowTheLeader.tla) says what each phone shows and what the server holds; proofs/cases/app/Sources/FollowReplay plays the
same steps on two phones made of the app's own files. Needs the TLC that scripts/proofs.sh fetches, and Swift on a Mac.
"""

import argparse
import glob
import os
import re
import subprocess
import sys
import tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
CASES = os.path.dirname(HERE)
SPECS = os.path.join(os.path.dirname(CASES), "tla")
TOOLS = os.environ.get("NEW_PROJECT_TOOLS") or os.path.join(os.environ.get("XDG_CACHE_HOME") or os.path.expanduser("~/.cache"), "new-project")
JAR = os.path.join(TOOLS, "tla2tools-1.7.4.jar")
# The longest random order, in steps.
DEPTH = 45


def constants(config, most=99):
    """The setup a settings file checks: its CONSTANTS part, with `most` of each thing it counts, since an order names every step itself.

    R7.cfg and R8.cfg give the leaders as TLC's own values, which it can swap; an order names them as text."""
    with open(os.path.join(SPECS, config), encoding="utf-8") as fh:
        setup = re.search(r"^CONSTANTS\n(?: .*\n)+", fh.read(), re.M).group(0)
    setup = re.sub(r"^ +(\w+) = \1\n", "", setup, flags=re.M)
    setup = re.sub(r"Leaders = \{(\w+), (\w+)\}", r'Leaders = {"\1", "\2"}', setup)
    return re.sub(r"(Max\w+ = )\d+", rf"\g<1>{most}", setup)


def tlc(work, setup, orders, run, options=()):
    """TLC on orders.tla: its whole output."""
    for source in glob.glob(os.path.join(SPECS, "*.tla")) + [os.path.join(HERE, "orders.tla")]:
        with open(source, encoding="utf-8") as fh, open(os.path.join(work, os.path.basename(source)), "w", encoding="utf-8") as out:
            out.write(fh.read())
    steps = [", ".join("<<" + ", ".join(f'"{word}"' for word in step.split()) + ">>" for step in order.split(", ")) for order in orders]
    with open(os.path.join(work, "chosen.tla"), "w", encoding="utf-8") as fh:
        fh.write("---- MODULE chosen ----\nOrders == <<" + ",\n".join(f"<<{s}>>" for s in steps) + ">>\n====\n")
    with open(os.path.join(work, "orders.cfg"), "w", encoding="utf-8") as fh:
        fh.write(setup + run)
    command = ["java", f"-Djava.io.tmpdir={work}", "-cp", JAR, "tlc2.TLC", "-workers", "1", "-deadlock", "-metadir", os.path.join(work, "states"),
               "-config", "orders.cfg", *options, "orders.tla"]
    return subprocess.run(command, cwd=work, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, check=False).stdout


def spec_says(work, rule, orders):
    """What the spec shows after each step of each order, or a stop when it does not allow one of them."""
    output = tlc(work, constants(f"{rule}.cfg"), orders, f"INIT StartOrder\nNEXT NextInOrder\nINVARIANTS Printed {rule}\n")
    if f"Error: Invariant {rule} is violated" in output:
        sys.exit(f"an order breaks {rule} in the spec itself")
    if "Model checking completed. No error has been found." not in output:
        sys.exit(f"TLC did not finish the orders: {output.strip().splitlines()[-1]}")
    says = {(int(which), int(step)): text for which, step, text in re.findall(r'<<\s*"says",\s*(\d+),\s*(\d+),\s*"(.*)"\s*>>', output)}
    for number, order in enumerate(orders, 1):
        for place, step in enumerate(order.split(", "), 1):
            if (number, place) not in says:
                sys.exit(f"order {number}: the spec does not allow step {place}, {step}")
    return [[says[number, place] for place in range(1, len(order.split(", ")) + 1)] for number, order in enumerate(orders, 1)]


def replay(rule):
    with open(os.path.join(CASES, f"{rule}.txt"), encoding="utf-8") as fh:
        orders = [line.strip() for line in fh if line.strip() and not line.startswith("#")]
    with tempfile.TemporaryDirectory() as work:
        broken = tlc(work, constants(f"{rule}.broken.cfg"), orders[:1], f"INIT StartOrder\nNEXT NextInOrder\nINVARIANT {rule}\n")
        if f"Error: Invariant {rule} is violated" not in broken:
            sys.exit(f"the first order of {rule}.txt does not break {rule} in the broken setup")
    with tempfile.TemporaryDirectory() as work:
        spec = spec_says(work, rule, orders)
    done = subprocess.run(["sh", os.path.join(CASES, "app", "run.sh"), "FollowReplay"], input="".join(f"{o}\n" for o in orders),
                          stdout=subprocess.PIPE, text=True, check=False)
    app = [line.split("; ") for line in done.stdout.splitlines()]
    if done.returncode or len(app) != len(orders):
        sys.exit(f"the app played {len(app)} of {len(orders)} orders")
    for number, (order, wanted, shown) in enumerate(zip(orders, spec, app), 1):
        for place, step in enumerate(order.split(", ")):
            got = shown[place] if place < len(shown) else "nothing"
            if got != wanted[place]:
                sys.exit(f"order {number}, step {place + 1}, {step}: the spec says \"{wanted[place]}\", the app \"{got}\"")
    print(f"{len(orders)} orders, {sum(map(len, spec))} steps: the app shows what the spec says after each")


def at_random(count, seed):
    """Orders in which a tap on Lead the team reached the server, each once."""
    found = []
    with tempfile.TemporaryDirectory() as work:
        tlc(work, constants("R7.cfg", most=3), [], "INIT StartRandom\nNEXT NextAtRandom\n",
            ["-simulate", f"file={os.path.join(work, 'trace')},num={count * 40}", "-depth", str(DEPTH), "-seed", str(seed)])
        for path in sorted(glob.glob(os.path.join(work, "trace_*")), key=lambda p: [int(n) for n in re.findall(r"\d+", os.path.basename(p))]):
            with open(path, encoding="utf-8") as fh:
                steps = [" ".join(step) for step in re.findall(r'did = <<"(\w+)", "(\w+)">>', fh.read())]
            tapped = [s.split()[1] for s in steps if s.startswith("TakeLead")]
            if any(f"ServerPut {who}" in steps[steps.index(f"TakeLead {who}"):] for who in tapped):
                found.append(", ".join(steps))
    for order in list(dict.fromkeys(found))[:count]:
        print(order)


def main():
    parser = argparse.ArgumentParser(description="Plays a rule's orders in the spec and on the app's own code.")
    parser.add_argument("rule", nargs="?")
    parser.add_argument("--random", type=int, default=0)
    parser.add_argument("--seed", type=int, default=1)
    asked = parser.parse_args()
    if not os.path.isfile(JAR):
        sys.exit(f"no TLC at {JAR}; sh scripts/proofs.sh fetches it")
    if asked.random:
        at_random(asked.random, asked.seed)
    elif asked.rule:
        replay(asked.rule)
    else:
        parser.error("name a rule, or ask for --random orders")


if __name__ == "__main__":
    main()
