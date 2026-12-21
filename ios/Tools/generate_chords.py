#!/usr/bin/env python3
"""Turns one of chords-db's instrument files (MIT, @tombatossals/chords-db) into the compact shapes file the app bundles.

Usage: python3 ios/Tools/generate_chords.py guitar|ukulele path/to/<instrument>.json path/to/LICENSE
Guitar writes ios/Packages/ChordDiagrams/Sources/ChordDiagrams/ChordShapes.json, ukulele UkuleleShapes.json; both write ios/Packages/ChordDiagrams/chords-db-LICENSE.txt.
Frets are kept as chords-db gives them, low string to high (ukulele G C E A): relative to baseFret (1 = the base fret), 0 open, -1 muted.
Keys are named C C# D Eb E F F# G Ab A Bb B in every file, whichever spelling chords-db uses for the instrument.
"""
import json, os, sys

instrument, src, licence = sys.argv[1], sys.argv[2], sys.argv[3]
outputs = {"guitar": "ChordShapes.json", "ukulele": "UkuleleShapes.json"}
if instrument not in outputs:
    sys.exit(f"instrument must be one of {', '.join(outputs)}")
db = json.load(open(src, encoding="utf-8"))
strings = db["main"]["strings"]
names = {"Csharp": "C#", "Db": "C#", "Fsharp": "F#", "Gb": "F#"}
out = {"source": f"@tombatossals/chords-db {instrument}.json (MIT)", "keys": {}}
count = 0
for dbkey, chords in db["chords"].items():
    suffixes = {}
    for chord in chords:
        positions = []
        for p in chord["positions"]:
            positions.append({"f": p["frets"], "g": p.get("fingers", [0] * strings), "b": p.get("baseFret", 1), "r": p.get("barres", [])})
            count += 1
        suffixes[chord["suffix"]] = positions
    out["keys"][names.get(dbkey, dbkey)] = suffixes
here = os.path.dirname(os.path.abspath(__file__))
package = os.path.join(here, "..", "Packages", "ChordDiagrams")
dest = os.path.join(package, "Sources", "ChordDiagrams")
os.makedirs(dest, exist_ok=True)
with open(os.path.join(dest, outputs[instrument]), "w", encoding="utf-8") as f:
    json.dump(out, f, separators=(",", ":"), ensure_ascii=False)
with open(licence, encoding="utf-8") as f:
    text = f.read()
with open(os.path.join(package, "chords-db-LICENSE.txt"), "w", encoding="utf-8") as f:
    f.write("Chord shapes come from @tombatossals/chords-db (https://github.com/tombatossals/chords-db).\n\n" + text)
print(f"wrote {count} {instrument} positions for {sum(len(v) for v in out['keys'].values())} chords")
