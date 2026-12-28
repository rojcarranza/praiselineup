"""Writes R22.txt, the cases R22's proof and the app both answer: `python3 proofs/cases/R22_cases.py > proofs/cases/R22.txt`.

A case is "<step> ; <step> ; ..." on one phone, with a player who is not signed in at first. G is a church and V a band. The steps:

    in R Ruth Jansen   a person signs in under this name: R and T are in G and V, S is in V, N is in no group
    out keep           the person signs out and keeps their songs; "out erase" erases the phone
    end                the server ends the sign-in
    startover          a player who is not signed in erases the phone
    open V             the person opens another of their groups
    group, song, post, note <words>   the open group's name, a new song, a new post, or a note on a song's line
    date 2             the open group gets a date 2 days from today
    tab tools          a tab opens; the words are those a signal uses
    play tuner         practice starts with this tool
    stage, publish     stage mode starts, a setlist is published

First each count signed in and signed out, each number of days, and each way a sign-in ends. The rest are drawn with a fixed seed, and each
drawn case comes twice: the second time other people of the same groups write other words, which must send the same signals.
"""

import random

TABS = ["sunday", "library", "tools", "team", "settings"]
TOOLS = ["songClick", "backingBand", "metronome", "tuner", "loop", "ladder"]
COUNTS = [f"tab {tab}" for tab in TABS] + [f"play {tool}" for tool in TOOLS] + ["stage", "publish"]
EVERY = " ; ".join(COUNTS)
WORDS = {
    "name": [("Ruth Jansen", "Tom de Wit"), ("Anna", "library")],
    "group": [("Grace Church", "The Wanderers"), ("Hope", "band")],
    "song": [("Holy Holy Holy", "Abide with me"), ("Amazing Grace", "tuner")],
    "post": [("Pray for my mother", "Who brings coffee?"), ("Rehearsal moved", "stageModeUsed")],
    "note": [("softly here", "wait for the drums"), ("capo 3", "2-3")],
}


def drawn(draw):
    """One case, as steps that each hold the words of both tellings."""
    twice = lambda step: (step, step)
    writes = lambda kind: tuple(f"{kind} {words}" for words in draw.choice(WORDS[kind]))

    def enters():
        first, second = draw.choice([("R", "T"), ("T", "R"), ("S", "S"), ("N", "N")])
        names = draw.choice(WORDS["name"])
        return (f"in {first} {names[0]}", f"in {second} {names[1]}")

    steps = [enters()] if draw.random() < 0.7 else []
    for _ in range(draw.randint(7, 13)):
        kind = draw.choice(["count"] * 9 + ["words"] * 4 + ["date", "date", "open", "open", "in", "in", "in", "leave", "leave"])
        steps.append(
            twice(draw.choice(COUNTS)) if kind == "count"
            else writes(draw.choice(["group", "song", "post", "note"])) if kind == "words"
            else twice(f"date {draw.choice([-1, 0, 1, 2, 3, 4, 9])}") if kind == "date"
            else twice("open " + draw.choice("GV")) if kind == "open"
            else enters() if kind == "in"
            else twice(draw.choice(["out keep", "out erase", "end", "startover"])))
    steps.append(twice(draw.choice(COUNTS)))
    return steps


def cases():
    # Every count with nobody signed in, before and after each way out, and signed in as each kind of person.
    yield EVERY
    for person in ["R Ruth Jansen", "S Sam Bakker", "N Noa Smit"]:
        yield f"in {person} ; {EVERY}"
    for leaving in ["out keep", "out erase", "end"]:
        yield f"tab tools ; in R Ruth Jansen ; song Holy Holy Holy ; play loop ; {leaving} ; {EVERY} ; in S Sam Bakker ; play loop"
        yield f"in R Ruth Jansen ; stage ; {leaving} ; stage ; startover ; stage ; in R Ruth Jansen ; stage"
    # Every number of days to the next date, in the open group and in the other one.
    for days in [-1, 0, 1, 2, 3, 4, 40]:
        yield f"in R Ruth Jansen ; date {days} ; play tuner ; open V ; play tuner ; date 1 ; play tuner ; out keep ; in S Sam Bakker ; play tuner"
    # Every kind of word on the phone, in front of every count.
    yield ("in R Ruth Jansen ; group Grace Church ; song Holy Holy Holy ; post Pray for my mother ; note softly here ; "
           f"{EVERY} ; open V ; group The Wanderers ; song Abide with me ; {EVERY}")
    draw = random.Random(22)
    for _ in range(50):
        steps = drawn(draw)
        for telling in (0, 1):
            yield " ; ".join(step[telling] for step in steps)


if __name__ == "__main__":
    print("\n".join(cases()))
