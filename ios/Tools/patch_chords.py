#!/usr/bin/env python3
"""Corrects the bundled chord fingerings and adds the ones a chart can ask for (PLS-463). Reproducible and safe to run twice.

Usage: python3 ios/Tools/patch_chords.py [--check] <chords-db master guitar.json> <chords-db master ukulele.json>
The bundled files (ChordShapes.json, UkuleleShapes.json) are the base: every chord keeps its fingerings and their order, because a blind
refresh from chords-db would bring its wrong fingerings back. The tool then
  1. drops the stray "7sg" key and the fingerings chord_fixes.json lists as unreachable and wrong;
  2. replaces the fingerings chord_fixes.json lists with ones that sound the chord's notes (frets from the fix file, fingers worked out here);
  3. gives every fingering with impossible finger numbers a working set of fingers;
  4. adds from chords-db (guitar): the kinds 5, add11, sus2sus4 and maj7sus2, and every major and minor slash chord the file lacks, merged by
     bass pitch class so a bass spelled A♯ or B♭ is one bass; and adds a power chord (the root and fifth on four strings) for each ukulele root;
  5. checks that every fingering of a kind with a known formula sounds every required note and no note outside the chord.
--check changes nothing and fails when a file would change. The chords-db files are MIT licensed (see chords-db-LICENSE.txt).
"""
import json, os, sys, collections, itertools

HERE = os.path.dirname(os.path.abspath(__file__))
DEST = os.path.join(HERE, "..", "Packages", "ChordDiagrams", "Sources", "ChordDiagrams")
KEYS = ["C", "C#", "D", "Eb", "E", "F", "F#", "G", "Ab", "A", "Bb", "B"]
PC = {n: i for i, n in enumerate(KEYS)}
PC.update({"Db": 1, "D#": 3, "Gb": 6, "G#": 8, "A#": 10})
OPEN = {"guitar": [4, 9, 2, 7, 11, 4], "ukulele": [7, 0, 4, 9]}
OPEN_ABS = {"guitar": [40, 45, 50, 55, 59, 64], "ukulele": [67, 60, 64, 69]}
FILES = {"guitar": "ChordShapes.json", "ukulele": "UkuleleShapes.json"}
NEW_GUITAR_KINDS = ("5", "add11", "sus2sus4", "maj7sus2")

# suffix -> (all tones in semitones above the root, tones a player may leave out). Written from music theory, independent of the app's reader.
FORMULA = {
    "major": ([0, 4, 7], []), "minor": ([0, 3, 7], []), "dim": ([0, 3, 6], []), "dim7": ([0, 3, 6, 9], []),
    "sus2": ([0, 2, 7], []), "sus4": ([0, 5, 7], []), "sus2sus4": ([0, 2, 5, 7], []), "7sus4": ([0, 5, 7, 10], [7]), "aug": ([0, 4, 8], []),
    "5": ([0, 7], []), "6": ([0, 4, 7, 9], [7]), "69": ([0, 4, 7, 9, 2], [7, 0]), "7": ([0, 4, 7, 10], [7]), "7b5": ([0, 4, 6, 10], []),
    "aug7": ([0, 4, 8, 10], []), "9": ([0, 4, 7, 10, 2], [7, 0]), "9b5": ([0, 4, 6, 10, 2], [0]), "aug9": ([0, 4, 8, 10, 2], [0]),
    "7b9": ([0, 4, 7, 10, 1], [7, 0]), "7#9": ([0, 4, 7, 10, 3], [7, 0]), "11": ([0, 4, 7, 10, 2, 5], [4, 7, 2, 0]),
    "9#11": ([0, 4, 7, 10, 2, 6], [7, 0, 2]), "13": ([0, 4, 7, 10, 2, 5, 9], [7, 2, 5, 0]), "maj7": ([0, 4, 7, 11], [7]),
    "maj7b5": ([0, 4, 6, 11], []), "maj7#5": ([0, 4, 8, 11], []), "maj9": ([0, 4, 7, 11, 2], [7, 0]),
    "maj11": ([0, 4, 7, 11, 2, 5], [7, 2, 0, 4]), "maj13": ([0, 4, 7, 11, 2, 5, 9], [7, 2, 5, 0]), "m6": ([0, 3, 7, 9], [7]),
    "m7": ([0, 3, 7, 10], [7]), "m7b5": ([0, 3, 6, 10], []), "m9": ([0, 3, 7, 10, 2], [7, 0]), "m69": ([0, 3, 7, 9, 2], [7, 0]),
    "m11": ([0, 3, 7, 10, 2, 5], [7, 2, 0]), "mmaj7": ([0, 3, 7, 11], [7]), "mmaj7b5": ([0, 3, 6, 11], []),
    "mmaj9": ([0, 3, 7, 11, 2], [7, 0]), "mmaj11": ([0, 3, 7, 11, 2, 5], [7, 2, 0]), "add9": ([0, 4, 7, 2], [7]),
    "madd9": ([0, 3, 7, 2], [7]), "add11": ([0, 4, 7, 5], [7]), "maj7sus2": ([0, 2, 7, 11], [7]), "alt": ([0, 4, 6], []),
}


def absolute(sh):
    return [f + sh["b"] - 1 if f > 0 else f for f in sh["f"]]


def sounds(ins, sh):
    return {(OPEN[ins][i] + f) % 12 for i, f in enumerate(absolute(sh)) if f >= 0}


def lowest(ins, sh):
    return min((OPEN_ABS[ins][i] + f) for i, f in enumerate(absolute(sh)) if f >= 0) % 12


def split_chord(name):
    """'C#aug' -> ('C#', 'aug'); a bare root is 'major', 'Am' is 'minor'."""
    root = name[:2] if len(name) > 1 and name[1] in "#b" else name[:1]
    suffix = name[len(root):]
    return root, {"": "major", "m": "minor"}.get(suffix, suffix)


def parse_frets(text):
    return [-1 if x == "x" else int(x) for x in text.split()]


def fmt(frets):
    return " ".join("x" if f < 0 else str(f) for f in frets)


def finger_problems(sh):
    """Why a fingering's finger numbers cannot be played, as a list of reasons (empty when they can)."""
    ab, g, bad = absolute(sh), sh["g"], []
    if len(g) != len(ab):
        return ["length"]
    by_fret = collections.defaultdict(set)
    for f, x in zip(ab, g):
        if f <= 0 and x != 0:
            bad.append("a finger on an open or muted string")
        if f > 0 and not 1 <= x <= 4:
            bad.append("a pressed string without a finger")
        if f > 0 and x > 0:
            by_fret[x].add(f)
    for x, frets in by_fret.items():
        if len(frets) > 1:
            bad.append(f"finger {x} on frets {sorted(frets)}")
    placed = sorted((f, x) for x, frets in by_fret.items() for f in frets)
    for (f1, x1), (f2, x2) in zip(placed, placed[1:]):
        if f1 < f2 and x1 >= x2:
            bad.append(f"finger {x1} on fret {f1} is not below finger {x2} on fret {f2}")
    return bad


def assign_fingers(ab):
    """Finger numbers (0 open or muted, 1 to 4) for absolute frets, or None when four fingers cannot hold them. The lowest fret is one finger across
    its strings when no string between is open or lower (a muted one may lie under the bar); each other string takes the next finger up, in fret order."""
    pressed = [(i, f) for i, f in enumerate(ab) if f > 0]
    if not pressed:
        return [0] * len(ab)

    def attempt(barres):
        fingers, nxt = [0] * len(ab), 1
        for fret in sorted({f for _, f in pressed}):
            strings = [i for i, f in pressed if f == fret]
            if fret in barres:
                for i in strings:
                    fingers[i] = nxt
                nxt += 1
            else:
                for i in strings:
                    fingers[i] = nxt
                    nxt += 1
        return fingers if nxt <= 5 else None

    def can_bar(fret):
        strings = [i for i, f in pressed if f == fret]
        if len(strings) < 2:
            return False
        return all(ab[i] >= fret or ab[i] < 0 for i in range(strings[0], strings[-1] + 1))

    frets = sorted({f for _, f in pressed})
    options = [set()]
    barrable = [f for f in frets if can_bar(f)]
    for n in range(1, len(barrable) + 1):
        options += [set(c) for c in itertools.combinations(barrable, n)]
    # Prefer the lowest fret barred on its own, as a player would, then fewer barres.
    options.sort(key=lambda o: (len(o) > 0 and min(o) != frets[0], len(o)))
    for barres in options:
        fingers = attempt(barres)
        if fingers and not finger_problems({"f": ab, "g": fingers, "b": 1}):
            return fingers
    return None


def shape_from_frets(ab):
    """A bundled-form fingering (frets relative to a base fret) for absolute frets, with fingers and barres worked out."""
    pressed = [f for f in ab if f > 0]
    base = 1 if not pressed or max(pressed) <= 4 else min(pressed)
    if pressed and max(pressed) - base + 1 > 4:
        raise SystemExit(f"{fmt(ab)} spans more than four frets")
    fingers = assign_fingers(ab)
    if fingers is None:
        raise SystemExit(f"{fmt(ab)} cannot be held with four fingers")
    rel = [f - base + 1 if f > 0 else f for f in ab]
    return {"f": rel, "g": fingers, "b": base, "r": barres_of(rel, fingers)}


def barres_of(rel, fingers):
    """Relative frets that one finger holds across two or more strings, lowest first."""
    out = []
    for x in sorted(set(fingers) - {0}):
        frets = {rel[i] for i, g in enumerate(fingers) if g == x}
        if sum(1 for g in fingers if g == x) > 1 and len(frets) == 1:
            out.append(frets.pop())
    return sorted(out)


def fits(ins, sh, root, suffix, bass=None):
    """True when the fingering sounds every required note of the kind and none outside it (the bass counts for a slash chord)."""
    q = suffix
    if "/" in suffix:
        q = "minor" if suffix.split("/")[0] == "m" else "major"
    tones, optional = FORMULA[q]
    allt = {(root + t) % 12 for t in tones}
    need = allt - {(root + t) % 12 for t in optional}
    if bass is not None:
        allt = allt | {bass}
    s = sounds(ins, sh)
    return s <= allt and need <= s and (bass is None or lowest(ins, sh) == bass)


def convert(db, ins):
    names = {"Csharp": "C#", "Db": "C#", "Fsharp": "F#", "Gb": "F#"}
    n = db["main"]["strings"]
    return {names.get(k, k): {c["suffix"]: [{"f": p["frets"], "g": p.get("fingers", [0] * n), "b": p.get("baseFret", 1), "r": p.get("barres", [])}
                                            for p in c["positions"]] for c in cs} for k, cs in db["chords"].items()}


def patch(ins, keys, upstream, fixes):
    report = collections.Counter()
    for root, by in keys.items():
        by.pop("7sg", None)
    for kind, listing in (("drop", fixes["drop"]), ("replace", fixes["replace"])):
        for item in listing:
            if item["instrument"] != ins:
                continue
            root, suffix = split_chord(item["chord"])
            shapes = keys[root][suffix]
            old = parse_frets(item["frets"] if kind == "drop" else item["old"])
            at = next((i for i, sh in enumerate(shapes) if absolute(sh) == old), None)
            if at is None:
                if kind == "replace" and any(absolute(sh) == parse_frets(item["new"]) for sh in shapes):
                    continue
                if kind == "drop":
                    continue
                raise SystemExit(f"{ins} {item['chord']} {item['old']} is not in the bundled data")
            if kind == "drop":
                del shapes[at]
                report["dropped"] += 1
            else:
                shapes[at] = shape_from_frets(parse_frets(item["new"]))
                report["replaced"] += 1
    if ins == "guitar":
        for root, by in upstream.items():
            for suffix in NEW_GUITAR_KINDS:
                if suffix in upstream[root] and suffix not in keys[root]:
                    keys[root][suffix] = upstream[root][suffix]
                    report["new kind fingerings"] += len(upstream[root][suffix])
            have = {(("m" if "m" in s else ""), PC[s.split("/")[1]]) for s in keys[root] if "/" in s}
            for suffix, shapes in upstream[root].items():
                if "/" not in suffix:
                    continue
                key = (("m" if suffix.startswith("m") else ""), PC[suffix.split("/")[1]])
                if key in have or suffix in keys[root]:
                    continue
                good = [sh for sh in shapes if fits(ins, sh, PC[root], suffix, key[1])]
                if good:
                    keys[root][suffix] = good
                    have.add(key)
                    report["slash chords added"] += 1
                    report["slash fingerings added"] += len(good)
    else:
        for root, by in keys.items():
            if "5" not in by:
                by["5"] = [shape_from_frets(fixes["ukulelePowerChords"][root])]
                report["ukulele power chords"] += 1

    for root, by in keys.items():
        for suffix, shapes in by.items():
            for i, sh in enumerate(shapes):
                if finger_problems(sh):
                    ab = absolute(sh)
                    fingers = assign_fingers(ab)
                    if fingers is None:
                        raise SystemExit(f"{ins} {root}{suffix} fingering {i + 1} cannot be fingered")
                    sh["g"] = fingers
                    sh["r"] = barres_of(sh["f"], fingers)
                    report["fingers fixed"] += 1
    return report


def verify(ins, keys):
    bad = []
    for root, by in keys.items():
        for suffix, shapes in by.items():
            for i, sh in enumerate(shapes):
                base = "/" in suffix
                bass = PC[suffix.split("/")[1]] if base else None
                if (suffix in FORMULA or base) and not fits(ins, sh, PC[root], suffix, bass):
                    bad.append(f"{ins} {root}{suffix} fingering {i + 1} ({fmt(absolute(sh))}) sounds the wrong notes")
                if finger_problems(sh):
                    bad.append(f"{ins} {root}{suffix} fingering {i + 1}: {finger_problems(sh)[0]}")
    return bad


def main():
    args = [a for a in sys.argv[1:] if a != "--check"]
    if len(args) != 2:
        sys.exit(__doc__)
    fixes = json.load(open(os.path.join(HERE, "chord_fixes.json"), encoding="utf-8"))
    failed = False
    for ins, src in zip(("guitar", "ukulele"), args):
        path = os.path.join(DEST, FILES[ins])
        before = open(path, encoding="utf-8").read()
        doc = json.loads(before)
        if "corrected" not in doc["source"]:
            doc["source"] += ", corrected and extended by patch_chords.py"
        report = patch(ins, doc["keys"], convert(json.load(open(src, encoding="utf-8")), ins), fixes)
        text = json.dumps(doc, separators=(",", ":"), ensure_ascii=False)
        for problem in verify(ins, doc["keys"]):
            print("PROBLEM", problem)
            failed = True
        print(ins, dict(report), "changed" if text != before else "unchanged")
        if "--check" in sys.argv:
            failed = failed or text != before
        else:
            open(path, "w", encoding="utf-8").write(text)
    sys.exit(1 if failed else 0)


if __name__ == "__main__":
    main()
