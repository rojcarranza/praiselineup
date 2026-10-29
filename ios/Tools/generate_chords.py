#!/usr/bin/env python3
"""Turns chords-db's guitar.json (MIT, @tombatossals/chords-db) into the compact ChordShapes.json the app bundles.

Usage: python3 ios/Tools/generate_chords.py path/to/guitar.json path/to/LICENSE
Writes ios/PraiseEverywhere/ChordDiagrams/ChordShapes.json and chords-db-LICENSE.txt.
Frets are kept as chords-db gives them: relative to baseFret (1 = the base fret), 0 open, -1 muted.
"""
import json, os, sys

src, licence = sys.argv[1], sys.argv[2]
db = json.load(open(src, encoding="utf-8"))
keys = {"C": "C", "Csharp": "C#", "D": "D", "Eb": "Eb", "E": "E", "F": "F", "Fsharp": "F#", "G": "G", "Ab": "Ab", "A": "A", "Bb": "Bb", "B": "B"}
out = {"source": "@tombatossals/chords-db guitar.json (MIT)", "keys": {}}
count = 0
for dbkey, name in keys.items():
    suffixes = {}
    for chord in db["chords"][dbkey]:
        positions = []
        for p in chord["positions"]:
            positions.append({"f": p["frets"], "g": p.get("fingers", [0] * 6), "b": p.get("baseFret", 1), "r": p.get("barres", [])})
            count += 1
        suffixes[chord["suffix"]] = positions
    out["keys"][name] = suffixes
here = os.path.dirname(os.path.abspath(__file__))
dest = os.path.join(here, "..", "PraiseEverywhere", "ChordDiagrams")
os.makedirs(dest, exist_ok=True)
with open(os.path.join(dest, "ChordShapes.json"), "w", encoding="utf-8") as f:
    json.dump(out, f, separators=(",", ":"), ensure_ascii=False)
with open(licence, encoding="utf-8") as f:
    text = f.read()
with open(os.path.join(dest, "chords-db-LICENSE.txt"), "w", encoding="utf-8") as f:
    f.write("Chord shapes come from @tombatossals/chords-db (https://github.com/tombatossals/chords-db).\n\n" + text)
print(f"wrote {count} positions for {sum(len(v) for v in out['keys'].values())} chords")
