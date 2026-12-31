"""Writes R21.txt, the cases R21's proof and the app both answer: `python3 proofs/cases/R21_cases.py > proofs/cases/R21.txt`.

A case is "<song's key> <its tempo> <its chords> ; <who> <change> <value> ; ...". L leads the group, M is a member of it.
Every own change stands in front of every change for the team first, in a major and a minor song; the rest are drawn with a fixed seed.
"""

import random

MAJOR = "C Db D Eb E F F# G Ab A Bb B".split()
MINOR = "Cm C#m Dm Ebm Em Fm F#m Gm G#m Am Bbm Bm".split()
# As import and older charts spell them too: E#, Cb and the like.
ROOTS = "C C# Db D D# Eb E Fb E# F F# Gb G G# Ab A A# Bb B Cb B#".split()
QUALITIES = ["", "", "", "m", "7", "m7", "maj7", "sus4", "dim", "6/9", "add9", "m7b5"]


def chord(draw):
    kind = draw.random()
    if kind < 0.05:
        return "N.C."
    if kind < 0.1:
        return "/" + draw.choice(ROOTS)
    quality = draw.choice(QUALITIES)
    bass = "/" + draw.choice(ROOTS) if "/" not in quality and draw.random() < 0.3 else ""
    return draw.choice(ROOTS) + quality + bass


def key(draw):
    # A key saved from an older phone can be major for a minor song.
    return draw.choice(MAJOR + MINOR)


def change(draw, chords):
    who = draw.choice("LLM")
    tempo = str(draw.randint(40, 200))
    return who + " " + draw.choice([
        "key " + key(draw), "key " + key(draw), f"capo {draw.randint(0, 11)}", f"capo {draw.randint(0, 11)}", "lyrics " + draw.choice(["on", "off"]),
        "practice " + tempo, "stagetempo " + tempo, f"pages {draw.randint(1, 4)}", "turn", "turnback", "teamkey " + key(draw), "teamtempo " + tempo,
        "songtempo " + tempo, *[f"chord {draw.randrange(chords)} {chord(draw)}"] * 3])


def cases():
    own = ["key F#", "capo 3", "lyrics on", "practice 61", "stagetempo 62", "pages 3"]
    team = ["teamkey Bb", "teamtempo 97", "songtempo 98", "chord 1 F#m7/C#", "turn"]
    for song in ["C 80 C,G/B,Am7,F", "F#m 72 F#m,D,A/C#,E"]:
        for mine in own:
            for ours in team:
                yield f"{song} ; L {mine} ; M key E ; L {ours} ; M {ours}"
        # A chord picked while the song, the date and the person are each in another key.
        for mine in ["key F#", "capo 3", "key Ab ; L capo 5", "key B ; L practice 61"]:
            yield f"{song} ; L teamkey Bb ; L {mine} ; L chord 1 F#m7/C# ; M capo 2"
    # Chords whose letters the leader's own key does not show, F for E#, which must reach the chart under the name the song's own key uses.
    for song, mine, chords in [
        ("G 72 G,Em,C,D", "key F#", "D/F# E/G# G#dim /F# A7/C#"), ("G 72 G,Em,C,D", "key A ; L capo 3", "D/F# E/G# Bb C/Bb"),
        ("G 72 G,Em,C,D", "key B", "C/Bb D/F#"), ("Gm 72 Gm,Cm,D7,Bb", "key Ebm", "Eb Cm/Eb D7/F# F#dim"),
        ("C 72 C,F,G,Am", "key F#", "B7/D# E/G# F#dim7"),
    ]:
        for wanted in chords.split():
            yield f"{song} ; L {mine} ; L chord 2 {wanted}"
    # A chord whose notes the date's key prints under another letter, D#/G for E/G#, which a phone in a third key names from the song.
    yield "G 72 G,E/G#,C,D ; L teamkey F# ; M key A"
    draw = random.Random(21)
    for _ in range(132):
        chords = [chord(draw) for _ in range(draw.randint(1, 4))]
        steps = [change(draw, len(chords)) for _ in range(draw.randint(2, 7))]
        yield " ; ".join([f"{key(draw)} {draw.randint(50, 160)} {','.join(chords)}", *steps])


print("\n".join(cases()))
