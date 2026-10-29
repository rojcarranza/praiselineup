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
- `PraiseEverywhere/Import` – the SongSelect PDF reader (PDFKit text layer to chart, chords over their syllables) and the import model: one song per CCLI number, the review of what will be saved and what could not be read.
- `PraiseEverywhere/PracticeAudio` – the click: sample-accurate scheduling on an `AVAudioEngine`, count-in, tap tempo.
- `PraiseEverywhere/App`, `Screens` – the adaptive shell (iPhone tabs, iPad sidebar), the Library, Add song with Import song files and its review, Combine songs, the song chart with its dock and sheets, Settings and the Design system gallery.
- `PraiseEverywhereTests` – token parity against the CSS, fonts, settings, chord spelling in all 12 keys, chord diagrams, chart fit, the store, the click's drift and the import against the church's SongSelect folder read in place (`PE_WORSHIP_CHORDS` overrides its path; skipped where it is absent). `PraiseEverywhereUITests` – accessibility audit of every page, key change and click through the dock, and a screenshot harness.

The project uses folder-synchronised groups: add a file to a folder and it is in the target.

Launch arguments (used by tests and screenshots):

- `-peRoute sunday|library|tools|team|settings|gallery|gallery-<group>|song-<id>|combine|import` opens a page directly; song ids are `holy`, `fount`, `vision`, `well`, `grace`, and `ccli-<number>` for an imported song.
- `-peImport <path>|<path>` reads those song files or folders at launch for the import review (`-peRoute import`); with `-peImportSave` they are saved at once, so `-peRoute song-ccli-<number>` opens an imported chart.
- `-peResetStore` starts from an empty church store.
- `-peState key=value,...` sets a routed song's state: `key=A`, `capo=2`, `lyricsOnly=1`, `notes=0`, `fit=0`, `size=24`, `columns=2`, `practice=60`, `playing=1`, `autoScroll=1`, `ready=1`, `focus=1` (iPad), `page=1`, `smallest=20`, `part=drums`, `sheet=key|capo|display|chord:G`.
- Display settings are plain user defaults, so `-smallestTextSize 14 -myPart Chords -appearance Light|Dark|Automatic` override them for a run.

`TEST_RUNNER_PE_SHOTS_DIR=<folder> xcodebuild test ... -only-testing:PraiseEverywhereUITests/ChartStateScreenshots` photographs every chart state into that folder on the chosen simulator; without the variable the harness is skipped. `TEST_RUNNER_PE_SHOTS_ONLY=combine,library` retakes only those states. `TEST_RUNNER_PE_IMPORT_FILES=<path>|<path>` feeds the import states (the review and imported charts); without it they are skipped.
