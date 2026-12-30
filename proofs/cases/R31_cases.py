"""Writes R31.txt, the cases R31's proof and the app both answer: `python3 proofs/cases/R31_cases.py > proofs/cases/R31.txt`.

A case is "<song> -> <step> -> ...", the parts of each parted by ";":

- new;<title>;<artist>;<line or {directive}>;...        a song made from printed lines and a chart (songbook; for a starter song)
- file;<title>;<{directive}>;...                        a ChordPro file taken in
- sheet;<title>;writer=...;copyright=...;number=...;licence=...    a SongSelect sheet taken in
- save, reopen, edit;<field>=<typed>;..., again (Save as a new song), chart;<{directive}>;..., mix;<name>;<song>

Every credit the app once lost or read wrongly stands first, then each kind of song through each step, then songs and steps drawn with a fixed seed.
"""

import random

KNOWN = [
    "file;Song;{composer: Jane Writer};{lyricist: John Poet};{copyright: © 2024 Example};{ccli: 7014123}",
    "file;Song;{artist: Jane Writer};{artist: John Poet};{copyright: © 2024 One};{copyright: © 2024 Two}",
    "file;Song;{meta: artist Jane Writer};{meta: copyright © 2024 One}",
    "file;Song;{artist: Jane Writer};{copyright: © 2024 One};{ccli: 7014 123}",
    "file;Song;{artist: Jane Writer}",
    "songbook;All Hail the Power;Edward Perronet;Words: Edward Perronet (1779) · Music: Oliver Holden (1792);Public domain · Songbook",
    "songbook;Away in a Manger;Traditional;Traditional;Public domain · Songbook;Original 1907 hymn only",
    "new;Song;Jane Writer;Jane Writer;John Poet;© 2024 One;© 2024 Two;CCLI Song #7014123;CCLI Licence 99",
    "sheet;Song;writer=Jane Writer;writer=John Poet;copyright=© 2024 One;copyright=© 2024 Two;number=7014123;licence=CCLI Licence 99",
    "new;Song;Jane Writer;Jane Writer;© 2024 One;CCLI Song #22025 / Licence 99;{ccli: 22025 / Licence 99}",
    "new;Song;John Newto;Music: John Newto;Words: Jane -> edit;writers=Music: John Newton · Words: Jane",
    "new;Song;Björn;Music: Björn;Words: Jane -> edit;writers=Music: Björnsson · Words: Björn (1980)",
    "file;One;{artist: Jane};{copyright: © 1 Jane};{ccli: 11} -> mix;Both;file;Two;{artist: Bob};{copyright: © 2 Bob};{ccli: 22}",
    "new;Song;Anna Visser;Public domain;{lyricist: Anna Visser} -> again -> save",
    "new;Song;Anna Visser;Combined from One and Two;Anna Visser;© One;© Two;CCLI Song #22025;CCLI Licence 99 -> again",
    "file;Song;{composer: Jane Writer};{lyricist: John Poet} -> save",
    "new;Song; -> save",
]
STEPS = [
    "save", "reopen", "edit", "edit;title=New name", "edit;writers=New Writer", "edit;copyright=© 2025 New", "edit;number=123", "edit;number=",
    "chart;{artist: Old Writer}", "chart;{copyright: © 1980 Old}", "chart;{ccli: 5}", "chart", "mix;Both;new;Other;Bob;Bob;© 2 Bob;CCLI Song #22",
]

TITLES = ["Song", "Be Thou My Vision", " Holy, Holy ", "Joy to the World (Joe's version)", "Één naam", "A | B"]
WRITERS = [
    "John Newton", "Jane Writer", "John Poet", "Joe", "Joe Smith", "Jane Writer, John Poet", "Jane Writer | John Poet", "Jane Writer and John Poet",
    "Music: Jane Writer", "Words: John Poet", "Words: Edward Perronet (1779) · Music: Oliver Holden (1792)", " Jane Writer ", "Traditional",
    "Jane Writer · John Poet", "Words: ", "Björn Ånstrøm", "Combined from One and Two", "·", "Jane Writer,", "Music: Words: Joe",
]
RIGHTS = [
    "© 1978 Example Music", "© 2024 One", "© 2024 Two", "© 2024 One | © 2024 Two", "Public domain", "Public domain · Songbook", "Copyright 1990 Jane Writer",
    "COPYRIGHT 1990", "(C) 1990 Example", "All rights reserved", "Copyright not stated", "https://creativecommons.org/licenses/by/4.0/",
    "Original 1907 hymn only", "© 1978 Example CCLI Song #77", " © 2024 One ", "No copyright known", "© 1978 One, © 1990 Two",
]
NUMBERS = ["22025", "7014 123", "7014-123", "11", "none", "", "12a", " 22025 ", "22025 / Licence 99", "CCLI 7014-123, 5"]
CHURCH = ["CCLI Licence 1234567", "CCLI License 99"]


def directive(draw):
    name, value = draw.choice([
        ("artist", draw.choice(WRITERS)), ("artist", draw.choice(WRITERS)), ("composer", draw.choice(WRITERS)), ("lyricist", draw.choice(WRITERS)),
        ("copyright", draw.choice(RIGHTS)), ("copyright", draw.choice(RIGHTS)), ("ccli", draw.choice(NUMBERS)), ("comment", "by Jane Writer"),
        ("arranger", "Bob"),
    ])
    shape = draw.random()
    if shape < 0.15:
        return "{meta: " + draw.choice([name, name.upper()]) + " " + value + "}"
    if shape < 0.3:
        return " { " + name.capitalize() + " : " + value + " } "
    if shape < 0.33:
        return "{" + name + "}"
    return "{" + name + ": " + value + "}"


def line(draw):
    return draw.choice([
        draw.choice(WRITERS), draw.choice(WRITERS), draw.choice(RIGHTS), draw.choice(RIGHTS), "CCLI Song #" + draw.choice(NUMBERS), draw.choice(CHURCH), ""])


def some(draw, most, one):
    return [one(draw) for _ in range(draw.randint(0, most))]


def song(draw):
    title = draw.choice(TITLES)
    kind = draw.random()
    if kind < 0.3:
        return ";".join(["file", title, *some(draw, 6, directive)])
    if kind < 0.45:
        digits = [n for n in NUMBERS if n.isdigit()]
        return ";".join(
            ["sheet", title, *("writer=" + w for w in some(draw, 3, lambda d: d.choice(WRITERS).strip(" ,·")) if w),
             *("copyright=" + c.strip() for c in some(draw, 2, lambda d: d.choice(RIGHTS))), *("number=" + n for n in draw.sample(digits, draw.randint(0, 1))),
             *("licence=" + c for c in draw.sample(CHURCH, draw.randint(0, 1)))])
    return ";".join([draw.choice(["new", "new", "songbook"]), title, draw.choice(WRITERS + [""]), *some(draw, 4, line), *some(draw, 4, directive)])


def step(draw):
    kind = draw.random()
    if kind < 0.3:
        return "save"
    if kind < 0.45:
        return "reopen"
    if kind < 0.7:
        fields = [("title", TITLES), ("writers", WRITERS + ["", " "]), ("copyright", RIGHTS + [""]), ("number", NUMBERS)]
        return ";".join(["edit", *(f"{name}={draw.choice(values)}" for name, values in fields if draw.random() < 0.35)])
    if kind < 0.9:
        return ";".join(["chart", *some(draw, 4, directive)])
    return ";".join(["mix", draw.choice(TITLES), song(draw)])


def main():
    draw = random.Random(31)
    cases = list(KNOWN)
    for made in KNOWN:
        cases += [f"{made} -> {first} -> save" for first in STEPS]
    while len(cases) < 600:
        case = " -> ".join([song(draw), *some(draw, 6, step)])
        if case not in cases:
            cases.append(case)
    print("\n".join(cases))


if __name__ == "__main__":
    main()
