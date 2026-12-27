"""Prints R1's orders, one a line, for app/Sources/R1Orders, whose main.swift names the moves: R1_orders.py [longest].

Every order of up to three (or `longest`) edits, deletes, lost answers, app closes and refusals, by the server or by the phone itself, before the
first save is answered, for a song, a date and an event, each also with an edit made while the answer comes. Two edits in a row are one edit to
the sync, and a thing is deleted once. The phone refuses no event itself.
"""

import itertools
import sys

LONGEST = int(sys.argv[1]) if len(sys.argv) > 1 else 3

for kind in ("song", "date", "event"):
    for length in range(LONGEST + 1):
        for moves in map("".join, itertools.product("edlcr" if kind == "event" else "edlcrp", repeat=length)):
            if "ee" in moves or moves.count("d") > 1:
                continue
            print(kind, moves + "a")
            print(kind, moves + "m")
