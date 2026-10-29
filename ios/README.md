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
- `PraiseEverywhere/Domain` – the song model, the five starter hymns, the sample team and schedule (`Schedule.swift`) and the church store (songs, per-song preferences, team tempo, ready marks, who this person is, the leader's assignments) saved to Application Support.
- `PraiseEverywhere/Import` – the SongSelect PDF reader (PDFKit text layer to chart, chords over their syllables) and the import model: one song per CCLI number, the review of what will be saved and what could not be read.
- `PraiseEverywhere/PracticeAudio` – the click: sample-accurate scheduling on an `AVAudioEngine`, count-in, tap tempo.
- `PraiseEverywhere/App`, `Screens` – the adaptive shell (iPhone tabs, iPad sidebar), This Sunday with the lineup and the Schedule (`Screens/Sunday`), stage mode (`Screens/Stage`: the lineup full screen from the store, the right 70% of a tap forward and the left 30% back, pedal keys through a UIKit responder, Hold to exit, idle timer off, the drummer's locked tempo panel), the Library, Add song with Import song files and its review, Combine songs, the song chart with its dock and sheets, Settings and the Design system gallery. `App/Connectivity.swift` watches the network path for the Offline banner.
- `PraiseEverywhereTests` – token parity against the CSS, fonts, settings, chord spelling in all 12 keys, chord diagrams, chart fit, the store (including the schedule), the stage session (pages, songs, pedal keys, idle timer), the click's drift and the import against the church's SongSelect folder read in place (`PE_WORSHIP_CHORDS` overrides its path; skipped where it is absent). `PraiseEverywhereUITests` – accessibility audit of every page, key change and click through the dock, This Sunday's ready ring and the leader's assign sheet, stage mode (offline opening time, taps never leave, hold exits, arrow keys, the locked drummer panel) and two screenshot harnesses.

The project uses folder-synchronised groups: add a file to a folder and it is in the target.

Launch arguments (used by tests and screenshots):

- `-peRoute sunday|schedule|stage|library|tools|team|settings|gallery|gallery-<group>|song-<id>|combine|import` opens a page directly; song ids are `holy`, `fount`, `vision`, `well`, `grace`, and `ccli-<number>` for an imported song.
- `-peImport <path>|<path>` reads those song files or folders at launch for the import review (`-peRoute import`); with `-peImportSave` they are saved at once, so `-peRoute song-ccli-<number>` opens an imported chart.
- `-peResetStore` starts from an empty church store.
- `-peState key=value,...` sets a routed song's state: `key=A`, `capo=2`, `lyricsOnly=1`, `notes=0`, `fit=0`, `size=24`, `columns=2`, `practice=60`, `playing=1`, `autoScroll=1`, `ready=1`, `focus=1` (iPad), `page=1`, `smallest=20`, `part=drums`, `sheet=key|capo|display|chord:G`. For every route it also sets who this person is and how This Sunday stands: `me=leader|member|<name>` (Anna Visser leads, Daniel Bakker plays keys), `readySongs=holy+fount`, `offline=1`, `announce=0` (the announcement dismissed), `unscheduled=1`, `stageSong=4` (stage mode starts on that song).
- Display settings are plain user defaults, so `-smallestTextSize 14 -myPart Chords -appearance Light|Dark|Automatic -stageAppearance Dark|Light` override them for a run.
- `-peTiming 1` makes stage mode report each song's opening time (from the tap or key that asked for it to its chart being fitted) as the position overline's accessibility value, for the stage UI tests.

Run the UI tests on an iOS 27.0 simulator: the iPhone 18 Pro is the gate device, and the stage and This Sunday suites also run on the iPad Pro 11 (the accessibility audit does not yet cover the iPad's split layouts, where the song pane beside This Sunday shows the dock the song page exempts). The iOS 27.1 simulator runtime, the iPhone Duo's, delivers no key press from the test harness to the app (a key typed into a text field lands nowhere while typed text does), so the stage pedal-key test skips itself there.

`TEST_RUNNER_PE_SHOTS_DIR=<folder> xcodebuild test ... -only-testing:PraiseEverywhereUITests/ChartStateScreenshots` photographs every chart state into that folder on the chosen simulator, and `-only-testing:PraiseEverywhereUITests/SundayStageScreenshots` every This Sunday, Schedule and stage mode state; without the variable the harnesses are skipped. `TEST_RUNNER_PE_SHOTS_ONLY=combine,library` retakes only those states. `TEST_RUNNER_PE_IMPORT_FILES=<path>|<path>` feeds the import states (the review and imported charts); without it they are skipped.
