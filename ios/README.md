# Praise Everywhere iOS app

SwiftUI app for iPhone and iPad (iOS and iPadOS 27.1 minimum). Build with Xcode 27.1.

```sh
export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
xcodebuild -project ios/PraiseEverywhere.xcodeproj -scheme PraiseEverywhere \
  -destination 'platform=iOS Simulator,name=<device>' test
```

- `PraiseEverywhere/DesignSystem/Tokens` – tokens generated from the delivered CSS (`python3 ios/Tools/generate_tokens.py`), colour, spacing, motion and type helpers.
- `PraiseEverywhere/DesignSystem/Components` – the 27 design-system components.
- `PraiseEverywhere/DesignSystem/Fonts` – Figtree, Newsreader and JetBrains Mono (TTF) with their SIL OFL texts.
- `PraiseEverywhere/ChordKit` – note spelling, chords, letter-true transposition, capo shapes and the ChordPro parser/writer.
- `PraiseEverywhere/ChordDiagrams` – guitar shapes compacted from chords-db (MIT, `chords-db-LICENSE.txt`; regenerate with `python3 ios/Tools/generate_chords.py <chords-db>/lib/guitar.json`).
- `PraiseEverywhere/Domain` – the song model, the five starter hymns and the church store (songs, per-song preferences, team tempo, ready marks) saved to Application Support.
- `PraiseEverywhere/PracticeAudio` – the click: sample-accurate scheduling on an `AVAudioEngine`, count-in, tap tempo.
- `PraiseEverywhere/App`, `Screens` – the adaptive shell (iPhone tabs, iPad sidebar), the Library, Combine songs, the song chart with its dock and sheets, Settings and the Design system gallery.
- `PraiseEverywhereTests` – token parity against the CSS, fonts, settings, chord spelling in all 12 keys, chord diagrams, chart fit, the store and the click's drift. `PraiseEverywhereUITests` – accessibility audit of every page, key change and click through the dock, and a screenshot harness.

The project uses folder-synchronised groups: add a file to a folder and it is in the target.

Launch arguments (used by tests and screenshots):

- `-peRoute sunday|library|tools|team|settings|gallery|gallery-<group>|song-<id>|combine` opens a page directly; song ids are `holy`, `fount`, `vision`, `well`, `grace`.
- `-peResetStore` starts from an empty church store.
- `-peState key=value,...` sets a routed song's state: `key=A`, `capo=2`, `lyricsOnly=1`, `notes=0`, `fit=0`, `size=24`, `columns=2`, `practice=60`, `playing=1`, `autoScroll=1`, `ready=1`, `focus=1` (iPad), `page=1`, `smallest=20`, `part=drums`, `sheet=key|capo|display|chord:G`.
- Display settings are plain user defaults, so `-smallestTextSize 14 -myPart Chords -appearance Light|Dark|Automatic` override them for a run.

`TEST_RUNNER_PE_SHOTS_DIR=<folder> xcodebuild test ... -only-testing:PraiseEverywhereUITests/ChartStateScreenshots` photographs every chart state into that folder on the chosen simulator; without the variable the harness is skipped. `TEST_RUNNER_PE_SHOTS_ONLY=combine,library` retakes only those states.
