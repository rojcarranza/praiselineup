"""Writes R19.txt, the cases R19's proof and the app both answer: `python3 proofs/cases/R19_cases.py > proofs/cases/R19.txt`.

A case is "<phone> <step> ; <phone> <step> ; ...", on phones 1 and 2. A leads the group and B is a member. S is the group's song on its
date, and H a starter song the app carries. The steps:

    in A                    A signs in, and the phone syncs
    out keep, out erase     the person signs out and keeps their songs here, or erases the phone
    end                     the server ends the sign-in
    mark S can-play         a progress mark: learning, can-play, by-heart or none
    practise S date 61      a practice tempo, set on the date's chart or on Library's; "ladder" is one the tempo ladder reached
    day 3                   a day practised
    ready S on              a ready mark for the date, or off
    save S date             Save for team, with the tempo the panel shows
    setlist                 a leader publishes the date's setlist again
    sync                    what waits is sent, and the server's news read

First each kind of practice before and after each change for the team, then each kind on a phone that goes to another person, then a change on
one phone of a person that has not read another setting they changed on their other phone; the rest are drawn with a fixed seed. Every tempo is
another number, so none is right by chance, and a person syncs before they sign out.
"""

import random

PRACTICE = ["mark S can-play", "mark H by-heart", "practise S date 61", "practise S library 62", "practise H library 63", "ladder S date 64", "day 3"]
# What a phone that has not synced changes, beside the newer setting of the same song it has not read.
UNREAD = [
    ("practise S date 61", ["mark S can-play", "mark S none", "save S date", "save S library"]),
    ("mark S can-play", ["practise S date 61", "ladder S library 62", "save S date", "save S library"]),
    ("practise H library 63", ["mark H by-heart", "mark H none"]),
    ("mark H by-heart", ["practise H library 63"]),
]
FOR_TEAM = ["ready S on", "save S date", "save S library", "setlist"]
BOTH = "1 sync ; 2 sync ; 1 sync"


def drawn(draw):
    tempo = iter(draw.sample(range(40, 72), 12))
    who = {}
    steps = []

    def step(phone, text):
        steps.append(f"{phone} {text}")

    for phone, person in [("1", "A"), ("2", "B")]:
        step(phone, f"in {person}")
        who[phone] = person
    for _ in range(draw.randint(6, 14)):
        phone = draw.choice("12")
        if phone not in who:
            who[phone] = draw.choice("AB")
            step(phone, "in " + who[phone])
            continue
        song = draw.choice("SSH")
        place = draw.choice(["date", "library"]) if song == "S" else "library"
        kind = draw.choice(["mark", "mark", "practise", "practise", "day", "ready", "save", "setlist", "sync", "sync", "leave"])
        if kind == "mark":
            step(phone, f"mark {song} {draw.choice(['learning', 'can-play', 'by-heart', 'none'])}")
        elif kind == "practise":
            step(phone, f"{draw.choice(['practise', 'ladder'])} {song} {place} {next(tempo, 39)}")
        elif kind == "day":
            step(phone, f"day {draw.randint(1, 9)}")
        elif kind == "ready":
            step(phone, f"ready S {draw.choice(['on', 'on', 'off'])}")
        elif kind == "save":
            # Two leaders' phones that save one song at once ask "your version or theirs", which is R3's.
            step(phone, f"save S {place if song == 'S' else 'date'}")
            steps.extend(BOTH.split(" ; "))
        elif kind == "leave":
            step(phone, "sync")
            step(phone, draw.choice(["out keep", "out keep", "out erase", "end"]))
            # Practice days live on one phone, so whether the first person finds theirs again after another is not the rule's to say.
            who[phone] = "B" if who[phone] == "A" else "A"
            step(phone, "in " + who[phone])
        else:
            step(phone, kind)
    return " ; ".join(steps + [BOTH])


def cases():
    for person, other in [("1", "2"), ("2", "1")]:
        for practice in PRACTICE:
            for change in FOR_TEAM:
                yield f"1 in A ; 2 in B ; {person} {practice} ; {person} {change} ; {BOTH}"
                yield f"1 in A ; 2 in B ; {person} {change} ; {person} {practice} ; {BOTH}"
    everything = " ; ".join(f"1 {practice}" for practice in ["mark S by-heart", "mark H learning", "practise S date 61", "practise H library 63", "day 3"])
    for first, second in ["BA", "AB"]:
        for leaving in ["out keep", "out erase", "end"]:
            for practice in PRACTICE:
                yield f"1 in {first} ; 1 {practice} ; 1 sync ; 1 {leaving} ; 1 in {second}"
            # The next person then changes a setting of their own, and reads it on their other phone.
            yield f"1 in {first} ; {everything} ; 1 sync ; 1 {leaving} ; 1 in {second} ; 1 practise S date 65 ; 1 sync ; 2 in {second}"
            # The same person comes back.
            yield f"1 in {first} ; {everything} ; 1 ready S on ; 1 sync ; 1 {leaving} ; 1 in {first} ; 2 in {second}"
    for newer, changes in UNREAD:
        for change in changes:
            yield f"1 in A ; 2 in A ; 1 {newer} ; 1 sync ; 2 {change} ; 2 sync ; 1 sync"
    draw = random.Random(19)
    for _ in range(100):
        yield drawn(draw)


if __name__ == "__main__":
    print("\n".join(cases()))
