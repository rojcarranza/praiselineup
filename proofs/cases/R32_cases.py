"""Writes R32.txt, the cases R32's proof and the app both answer: `python3 proofs/cases/R32_cases.py > proofs/cases/R32.txt`.

A case is "<step> ; <step> ; ...". Ruth leads two churches, G and H, and a band, V, and G is open first. A and B are catalog songs. The steps:

    licence A 1     the owner has a licence for A until time 1; "-" is one with no end
    end A           the owner ends A's licence now
    on G, off G     the owner switches the catalog on or off for G
    team G A        a teammate puts A on G's date; undo G A takes it off
    tick            time moves on by 1
    refresh         Ruth comes back to the app, which then refreshes
    open H, leave   she opens another group, or leaves the open one
    add A, drop A   she puts A on the open group's date, or takes it off

First each way a song can stop being offered, in front of each place it could still show; the rest are drawn with a fixed seed.
"""

import random

BOTH = "licence A - ; licence B {} ; on G ; on H ; refresh ; open H ; refresh ; open G"


def drawn(draw, timed):
    song = lambda: draw.choice("AAB")
    group = lambda: draw.choice("GGHHV")
    ticks = 0
    # Each tick takes a second to play, so most cases have none.
    ends = ["12", "-1"] if timed else ["-", "-"]
    steps = ["licence A " + draw.choice(ends[1]), "licence B " + draw.choice(ends[0]), "on G", draw.choice(["on H", "off H"]), "refresh"]
    for _ in range(draw.randint(6, 12)):
        step = draw.choice([
            "refresh", "refresh", "refresh", "open " + group(), "open " + group(), "add " + song(), "add " + song(), "drop " + song(),
            f"team {draw.choice('GH')} {song()}", f"undo {draw.choice('GH')} {song()}", "end " + song(), "tick", draw.choice(["on ", "off "]) + draw.choice("GH"),
            draw.choice(["leave", "refresh", "refresh", "licence A -"])])
        if step == "tick":
            ticks += 1
            if not timed or ticks > 2:
                continue
        steps.append(step)
    return " ; ".join(steps + ["refresh"])


def cases():
    for stop in ["end A", "off G", "off H", "off G ; off H", "tick", "end A ; end B"]:
        # On no date, on the open church's date, on the other church's, and with the band open.
        for place in ["", "add A ; add B ; ", "open H ; add A ; add B ; open G ; ", "open V ; "]:
            yield f"{BOTH.format(1 if stop == 'tick' else '-')} ; {place}{stop} ; refresh ; add A ; open H ; add B ; refresh"
    # A phone that first reads the church after the licence ended, and a teammate's date.
    yield "licence A - ; on G ; team G A ; end A ; refresh ; drop A ; add A ; refresh"
    yield "licence A 1 ; on G ; team G A ; refresh ; tick ; drop A ; add A ; refresh"
    # Only one church is offered the catalog, and the person leaves it.
    yield "licence A - ; on G ; refresh ; open H ; add A ; refresh ; open G ; add A ; leave ; refresh ; leave ; refresh"
    # The licence is renewed.
    yield "licence A 1 ; on G ; refresh ; tick ; refresh ; licence A - ; refresh ; add A ; end A ; refresh"
    draw = random.Random(32)
    for n in range(92):
        yield drawn(draw, timed=n % 4 == 0)


if __name__ == "__main__":
    print("\n".join(cases()))
