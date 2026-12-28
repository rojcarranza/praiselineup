"""Writes R27.txt, the cases R27's proof and the app both answer: `python3 proofs/cases/R27_cases.py > proofs/cases/R27.txt`.

A case is "<step> ; <step> ; ...", played on the phone of Ruth, who is in a church and a band. G1 and G2 are dates of the church, whose page is
open in the app, H1 and H2 dates of the band. A moment is "<day>-<hour>:<minute>" in UTC. The phone starts on day 0 at 08:00 in Amsterdam, where
the clock reads an hour more. The steps:

    date G1 3-20:30         the phone hears of a date, or that it moved; with "songs" after it, the date has a setlist
    drop G1                 it hears that the date is gone
    remind 18:00            she sets the daily practice reminder, for a time her clock reads; remind off
    stage, exit             she opens or leaves stage mode
    behind, front, close    she goes to another app, comes back, or closes the app
    zone london             she travels
    until 3-21:00           time passes
    push                    the server sends its day-before reminder
    slow 3, added           the third reminder handed to the system from now on waits there, until "added"

First a date at every distance from the reminder, then each way a plan can go stale; the rest are drawn with a fixed seed.
"""

import random

ZONES = {"amsterdam": 60, "london": 0, "newyork": -300, "kolkata": 330, "tokyo": 540}
CLOCKS = ["00:15", "00:30", "07:00", "12:00", "17:30", "18:00", "20:00", "23:30"]


def moment(minutes):
    return f"{minutes // 1440}-{minutes % 1440 // 60:02}:{minutes % 60:02}"


def drawn(draw):
    now = 480
    steps = [f"remind {draw.choice(CLOCKS)}"]
    front, stage = True, False
    for _ in range(draw.randint(6, 14)):
        kinds = ["until", "until", "zone", "push"]
        kinds += ["date", "date", "date", "drop", "remind", "exit" if stage else "stage", "behind", "close"] if front else ["front", "front", "until"]
        kind = draw.choice(kinds)
        if kind == "until":
            now += draw.choice([30, 120, 300, 600, 1440, 1440, 2880])
            steps.append(f"until {moment(now)}")
        elif kind == "date":
            start = now + draw.randrange(30, 4 * 1440, 30)
            steps.append(f"date {draw.choice(['G1', 'G2', 'H1', 'H2'])} {moment(start)}{draw.choice(['', '', ' songs'])}")
        elif kind == "drop":
            steps.append(f"drop {draw.choice(['G1', 'G2', 'H1', 'H2'])}")
        elif kind == "remind":
            steps.append(f"remind {draw.choice(CLOCKS + ['off'])}")
        elif kind == "zone":
            steps.append(f"zone {draw.choice(list(ZONES))}")
        else:
            steps.append(kind)
            front = {"behind": False, "close": False, "front": True}.get(kind, front)
            stage = {"stage": True, "exit": False, "close": False}.get(kind, stage)
    return " ; ".join(steps + [f"until {moment(now + 2 * 1440)}"])


def cases():
    # 18:00 in Amsterdam is 17:00 in UTC. The date starts from an hour before it to four hours after it, in either group, heard before or after.
    for start in ["1-16:00", "1-16:59", "1-17:00", "1-17:01", "1-18:30", "1-19:59", "1-20:00", "1-20:01", "1-21:00"]:
        yield f"remind 18:00 ; date G1 {start} ; close ; until 3-00:00"
        yield f"date H1 {start} ; remind 18:00 ; behind ; until 3-00:00"
        yield f"date H1 {start} songs ; remind 18:00 ; until 3-00:00"
        yield f"date G1 {start} ; until 1-17:00 ; behind ; push"
    # A date that moves to the reminder's evening, moves away or goes, and one after midnight.
    yield "remind 18:00 ; date G1 2-09:00 ; date G1 1-19:00 ; close ; until 3-00:00"
    yield "remind 18:00 ; date G1 1-19:00 ; date G1 2-09:00 ; close ; until 3-00:00"
    yield "remind 18:00 ; date H1 1-19:00 ; drop H1 ; close ; until 3-00:00"
    yield "remind 23:30 ; date H1 2-00:30 ; close ; until 3-00:00"
    yield "remind 18:00 ; remind off ; close ; until 3-00:00"
    # A plan that is still being handed over when the next one comes.
    for held in [1, 2, 4, 7]:
        yield f"slow {held} ; remind 18:00 ; date G1 1-19:00 ; added ; close ; until 3-00:00"
        yield f"slow {held} ; remind 18:00 ; date H1 3-19:00 ; added ; close ; until 4-00:00"
    yield "slow 1 ; remind 18:00 ; stage ; added ; behind ; until 1-00:00"
    yield "slow 3 ; remind 18:00 ; remind off ; added ; close ; until 4-00:00"
    # Travel with the app closed, behind another or in front, which plans again only once something reaches it.
    for zone in ZONES:
        for start in ["2-15:00", "2-19:00", "2-20:30", "2-22:00", "3-01:00"]:
            yield f"date G1 {start} ; remind 18:00 ; close ; until 1-08:00 ; zone {zone} ; until 4-00:00"
        yield f"date H1 2-20:30 ; remind 18:00 ; behind ; zone {zone} ; until 1-08:00 ; front ; close ; until 4-00:00"
        yield f"date H1 2-20:30 ; remind 18:00 ; zone {zone} ; until 4-00:00"
    # Stage mode on screen and behind another app, before midnight and after it.
    for clock, begins, ends in [("18:00", "0-16:30", "0-20:00"), ("00:30", "0-22:00", "1-01:00"), ("00:30", "0-23:10", "1-01:00")]:
        for middle in ["", " ; behind"]:
            yield f"remind {clock} ; until {begins} ; stage{middle} ; until {ends}"
            yield f"remind {clock} ; until {begins} ; stage{middle} ; until {ends} ; front ; exit ; until 2-20:00"
        yield f"remind {clock} ; until {begins} ; stage ; exit ; until {ends}"
        yield f"remind {clock} ; until {begins} ; stage ; close ; until {ends} ; front ; until 2-20:00"
    yield "until 0-17:00 ; stage ; push ; exit ; push"
    draw = random.Random(27)
    for _ in range(160):
        yield drawn(draw)


if __name__ == "__main__":
    print("\n".join(cases()))
