"""Writes R23.txt, the cases R23's proof and the app both answer: `python3 proofs/cases/R23_cases.py > proofs/cases/R23.txt`.

A case is "<step> ; <step> ; ...", played on one phone in Just me. Grace and Holy are songs, D1 and D2 are dates. The steps:

    save Grace, note Grace    the person adds a song, or puts a note on one
    plan Grace                they add a song and put it in their setlist
    publish                   the app writes the lists its widget and its share panel read, from what it holds now
    publish full              the same on a phone with no room, which refuses both lists; there is room again right after
    choose <choice>           they make one of CHOICES
    open Grace                they open a song's chart
    pick <pick> Grace         they make one of PICKS for a song in Listen
    share Grace               they save a song in the share panel, which waits for the app
    read Grace                the system keeps a web page the app read
    time Grace                the app looks for the song's recording, its lyrics, a track of it and its tempo: four answers
    playlist D1               the app saves a date's playlist: one answer
    connect, spotify          the person signs in to Spotify (two answers), or the app uses the sign-in, which asks for a new token (one)
    answer                    the oldest request waiting is answered
    front                     the app comes to the front and picks up what the share panel saved
    noaccess                  the person takes Calendar away from the app
    relaunch                  the app is closed and opened again
    unreadable                the store's file is broken and the app is opened again, which keeps the file aside
    erase                     Start over
    erase full                Start over on a phone with no room, which refuses the lists the app writes again; there is room again right after

First each thing alone, with Start over and without; then each lookup with Start over before each of its answers; then what the store's file
holds, on a phone with no room, and with a song added after Start over; then the lists the app writes, which it writes again after Start over, with room and without; the rest are drawn
with a fixed seed, the last of them on a phone with no room or with those lists.
"""

import random

CHOICES = [
    "part", "appearance", "stage-look", "old-stage-look", "theme", "text-size", "edit-scope", "song-order", "click-sound", "click-volume", "tuner",
    "pitch", "focus", "mute", "goal", "reminder", "reminder-time", "share-target", "owner", "switches", "announcement", "counted", "calendar",
    "diagrams", "tuner-sound", "plus", "starter-songs", "songbook-pick", "library-name", "library-look", "hidden-guide", "parts",
]
PICKS = ["link", "spotify", "apple", "spotify-sing-along", "apple-sing-along", "sing-along"]
SINGLE = (
    ["save Grace", "save Grace ; note Grace", "open Grace", "share Grace", "share Grace ; front", "read Grace", "save Grace ; unreadable"]
    + [f"choose {c}" for c in CHOICES] + [f"pick {p} Grace" for p in PICKS])
STORED = ["plus", "starter-songs", "songbook-pick", "library-name", "library-look", "hidden-guide", "parts"]
IN_THE_STORE = ["save Grace", "save Grace ; note Grace", "share Grace ; front", "save Grace ; unreadable", "save Grace ; unreadable ; save Holy"] + [f"choose {c}" for c in STORED]
IN_THE_LISTS = ["save Grace ; publish", "plan Grace ; publish", "share Grace ; front ; publish", "plan Grace ; publish ; plan Holy ; publish full"]
LISTS = ["plan Grace", "plan Holy", "publish", "publish", "publish full"]
LOOKUPS = {"time Grace": 4, "playlist D1": 1, "connect": 2, "connect ; answer ; answer ; spotify": 1}
SONGS, DATES = ["Grace", "Holy"], ["D1", "D2"]


def drawn(draw, more=()):
    song = lambda: draw.choice(SONGS)
    steps = []
    for _ in range(draw.randint(8, 18)):
        steps.append(draw.choice([
            f"save {song()}", f"note {song()}", f"choose {draw.choice(CHOICES)}", f"choose {draw.choice(CHOICES)}", f"open {song()}",
            f"pick {draw.choice(PICKS)} {song()}", f"share {song()}", f"read {song()}", f"time {song()}", f"playlist {draw.choice(DATES)}", "connect",
            "spotify", "answer", "answer", "answer", "answer", "answer", "front", "relaunch",
            draw.choice(["noaccess", "unreadable", "erase", "erase"]), *more]))
    alone = [step for step in more if step.startswith("publish")]
    after = [draw.choice(["answer", "answer", "answer", "front", "relaunch", *alone]) for _ in range(draw.randint(0, 5))]
    return " ; ".join(steps + ["erase"] + after)


def cases():
    for step in SINGLE:
        yield step
        yield f"{step} ; erase ; front ; relaunch"
    yield "choose calendar ; noaccess ; erase ; relaunch"
    for lookup, answers in LOOKUPS.items():
        for before in range(answers + 1):
            asked = " ; ".join([lookup] + ["answer"] * before)
            yield asked
            yield " ; ".join([asked, "erase"] + ["answer"] * 4)
            yield " ; ".join([asked, "erase", "relaunch", "answer"])
    for step in IN_THE_STORE:
        yield f"{step} ; erase full ; front ; relaunch"
        # Start over saves nothing itself: a choice it forgot reaches the file with the next song.
        yield f"{step} ; erase ; save Holy"
    for step in IN_THE_LISTS:
        yield step
        yield f"{step} ; erase ; publish ; front ; relaunch"
        yield f"{step} ; erase full ; publish full ; front ; relaunch"
    # What the next person does after Start over is theirs, and an answer still on its way to the one before is not kept beside it.
    yield "time Grace ; answer ; erase ; save Holy ; answer ; time Holy ; answer ; answer ; answer ; answer"
    yield "connect ; answer ; answer ; spotify ; erase ; connect ; answer ; answer ; answer"
    yield "playlist D1 ; erase ; playlist D2 ; answer ; answer"
    draw = random.Random(23)
    for _ in range(110):
        yield drawn(draw)
    for _ in range(40):
        yield drawn(draw).replace("erase", "erase full")
    for _ in range(40):
        yield drawn(draw, LISTS).replace("erase", draw.choice(["erase", "erase full"]))


if __name__ == "__main__":
    print("\n".join(cases()))
