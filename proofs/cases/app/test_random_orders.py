#!/usr/bin/env python3
"""Tests for random-orders.sh: how it shares out the orders and what it refuses.

Intent (issue #1510): each push plays about 500 random orders and fails when one breaks a fact, with the seed printed and the order in its
last line, the only one scripts/proofs.sh shows; a kind of change the app queues that no order played fails too. A check that played
nothing, or whose program died, must not pass. The comparison with the
real server replays what each part wrote down, so an order without a record is one it never compared.

The program is a stand-in that writes down the orders it was asked for; the real one builds the app, and R28.sh runs it.
Run with: python3 proofs/cases/app/test_random_orders.py
"""

import os
import shutil
import subprocess
import tempfile
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
PROGRAM = """#!/bin/sh
case ${1:-} in
kinds) printf 'song\\npost\\n' ;;
random)
  echo "$2 $3 $4" >> "$PL_ASKED"
  [ -z "${PL_ORDER_RECORD:-}" ] || echo "orders from $3" > "$PL_ORDER_RECORD"
  echo "queued song"
  [ "$3" != 0 ] || [ -n "${PL_NO_POST:-}" ] || echo "queued post"
  if [ -n "${PL_CRASHES:-}" ] && [ "$3" != 0 ]; then echo "Fatal error: no answer" >&2; exit 133; fi
  if [ -n "${PL_BREAKS:-}" ] && [ "$3" != 0 ]; then echo "problem: $PL_BREAKS (order $3 of seed $2)"; exit 1; fi ;;
*) [ -z "${PL_ORDER_RECORD:-}" ] || echo "listed orders" > "$PL_ORDER_RECORD"
  while read -r _; do echo kept; done ;;
esac
"""


class RandomOrders(unittest.TestCase):
    def setUp(self):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.folder = folder.name
        for name in ("random-orders.sh", "replay.sh", "run.sh"):
            shutil.copy(os.path.join(HERE, name), self.folder)
        self.write("program", PROGRAM)
        self.write("build.sh", f"#!/bin/sh\necho '{self.folder}/program'\n")
        self.write("random-orders.txt", "# a comment\nA adds song => kept\n")
        self.asked = self.write("asked", "")

    def write(self, name, text):
        path = os.path.join(self.folder, name)
        with open(path, "w") as f:
            f.write(text)
        os.chmod(path, 0o755)
        return path

    def play(self, *args, **env):
        done = subprocess.run(["sh", os.path.join(self.folder, "random-orders.sh"), *args], env=dict(os.environ, PL_ASKED=self.asked, **env),
                              stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
        with open(self.asked) as f:
            asked = [tuple(int(n) for n in line.split()) for line in f]
        return done.returncode, done.stdout.splitlines(), asked

    def test_every_order_is_played_once_whatever_the_count(self):
        for count in (1, 2, 3, 500):
            self.write("asked", "")
            status, out, asked = self.play("7", str(count), PL_NO_POST="")
            self.assertEqual(status, 0, out)
            numbers = [n for _, first, size in asked for n in range(first, first + size)]
            self.assertEqual(sorted(numbers), list(range(count)))
            self.assertIn(f"playing {count} random orders of seed 7", out)

    def test_an_order_that_breaks_a_fact_is_the_last_line(self):
        status, out, _ = self.play("7", "9", PL_ORDER_PARTS="3", PL_BREAKS="phone A shows no post: A offline ; A writes post")
        self.assertEqual((status, out[-1]), (1, "problem: phone A shows no post: A offline ; A writes post (order 6 of seed 7)"))

    def test_a_program_that_dies_is_no_pass(self):
        status, out, _ = self.play("7", "9", PL_ORDER_PARTS="3", PL_CRASHES="1")
        self.assertEqual((status, out[-1]), (1, "problem: part 2 of seed 7 ended with 133: Fatal error: no answer"))

    def test_a_kind_of_change_no_order_queued_is_named(self):
        status, out, _ = self.play("7", "9", PL_NO_POST="1")
        self.assertEqual((status, out[-1]), (1, "problem: none of these orders queued a post change (Sources/RandomOrders/Kinds.swift)"))

    def test_a_kept_order_that_ends_another_way_fails(self):
        self.write("random-orders.txt", "A adds song => PL-1\n")
        status, out, _ = self.play("7", "9")
        self.assertEqual((status, out[-1]), (1, 'problem: order "A adds song" ended as "kept", not "PL-1"'))

    def test_every_part_and_the_listed_orders_leave_a_record_for_the_real_server(self):
        records = os.path.join(self.folder, "records")
        os.mkdir(records)
        status, out, _ = self.play("7", "9", PL_ORDER_PARTS="3", PL_ORDER_RECORDS=records)
        self.assertEqual(status, 0, out)
        written = {}
        for name in os.listdir(records):
            with open(os.path.join(records, name)) as f:
                written[name] = f.read().strip()
        self.assertEqual(written, {"0": "orders from 0", "1": "orders from 3", "2": "orders from 6", "listed-1": "listed orders", "listed-2": "listed orders", "listed-3": "listed orders"})


if __name__ == "__main__":
    unittest.main()
