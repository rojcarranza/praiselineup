# PraiseLineup iOS app (project and target names are PraiseLineup)

SwiftUI app for iPhone and iPad (iOS and iPadOS 27.0 minimum).
Build with Xcode 27.1.

To put the latest `main` on your own iPhone or iPad, over Wi-Fi or a cable, run `ios/Tools/install_on_iphone.sh`, `ios/Tools/install_on_ipad.sh`, or `ios/Tools/install_on_iphone_and_ipad.sh` for both at the same time: each builds the app from a clean copy of `main`, installs it and opens it.
Their shared steps are in `ios/Tools/install_common.sh`.
The build automatically fetches the Google and Spotify client ids from Infisical and writes them into the app, so Sign in with Google and the Spotify player work without manual setup.
[Put PraiseLineup on an iPhone or iPad](../docs/iphone-and-testflight.md) has the one-time pairing, with or without a cable, and how to send the app to testers with TestFlight.

```sh
export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
# boots your own simulator and leaves it booted for the next run (AGENTS.md, "Simulators per task")
sh ios/Tools/task_simulator.sh run -- xcodebuild -project ios/PraiseLineup.xcodeproj -scheme PraiseLineup \
  -destination 'platform=iOS Simulator,id={udid}' test
```

The local packages' tests run on the Mac with no simulator, one package at a time:

```sh
python3 ios/Tools/package_tests.py -only-testing:DomainTests   # one package; DomainTests/DataRootTests for one suite of it
python3 ios/Tools/package_tests.py   # every package
```

Run them this way, not with a bare `swift test`, which leaves a file of each settings suite a test makes in your own `~/Library/Preferences`.

The app's builds stay in the checkout, in `DerivedData/` at its root (git ignores it), so removing a checkout removes its builds; Xcode's own default is a folder per checkout in `~/Library/Developer/Xcode/DerivedData` that nothing removes.
The app's names, devices and lowest iOS are in `ios/Tools/ios_project.sh`, which the build and simulator scripts read; `docs/IOS-RUNS.md` has what runs cost and how another app takes the scripts.
`ios/Tools/build_in_checkout.sh` sets this in the checkout's own Xcode settings of the project, and `gate_unit_tests.sh`, `task_simulator.sh run` and `up`, `compare_screenshots.sh`, `with_local_server.sh` and `with_share_page.sh` run it first (`python3 ios/Tools/test_build_in_checkout.py` tests this with the real `xcodebuild`).
Run it by hand once in a new checkout before a bare `xcodebuild` or before opening the project in Xcode.
A build that names `-derivedDataPath`, as the full run and the release scripts do, still goes there, and a build location you chose in Xcode stays.

The app, unit-test and UI-test targets build in Swift 6 language mode (`SWIFT_VERSION = 6.0` on each target in the project file), so the compiler refuses data races it can see.
The unit tests' `SyncStub` route closures belong to the main actor: the URL loading thread waits on the main actor to run each one, so a route must not block on the main queue itself.
`StubServer` and `SyncStub` each keep their routes, their log of requests and the rest of their state behind one lock, since a test and the URL loading threads both read and write them; a `SyncStub` route runs outside the lock.
`StubServer.waitUntilHeld` fails the test when the held request has not come within 30 seconds.
A test ends only after its own requests have: one still running when the next test resets the stub reaches that test's server.
`ios/Tools/tsan_unit_tests.sh` runs the unit tests under the Thread Sanitizer (`-enableThreadSanitizer YES`, and `swift test --sanitize thread` for the packages) for the full run; a reported race fails it.
It is slower than the unit tests.
Under it, one test takes a sample: `ChartFitTests.testAutoNeverNeedsMorePagesThanOneColumnAndNeverBreaksAWordOnEveryMeasuredScreen` fits one bundled song in five, evenly spread, since it took 892 s of the stage's 35.5 minutes on every song.
It asks the loaded process for the sanitizer, so an ordinary run always fits every song, and the full run runs it once more that way (below); no other test is narrowed.
`PictureSheetTests.testALongScannedPDFTakesLittleMoreMemoryThanOnePage` skips under it, since the sanitizer's own records count as the app's memory.
Xcode's sanitizer can crash by a bug of its own, in `MetaMap::AllocBlock`, which ended the stage on 24 December 2026 (issue #1318); LLVM fixed it in [llvm-project pull request 210716](https://github.com/llvm/llvm-project/pull/210716), which Xcode 27.3 does not have.
A run that failed only by that crash, as the stack in its log or its crash report shows (`ios/Tools/sanitizer_crash.py`), is run again whole, three runs at most, and the last one's result counts; a race report, any other failed test, any other crash and a crash that left no stack fail it (`python3 ios/Tools/test_sanitizer_crash.py` checks both rules).
That holds for a run xcodebuild passes too: when the app's process dies before xcodebuild heard which test had started, it runs that test again and fails none.
Once Xcode has the fix, remove the workaround: `ios/Tools/sanitizer_crash.py` says how to tell.

The slowest unit tests run only when their code changes, and in every full run.
The unit test command (`AGENTS.md`, "Build and test") sets `TEST_RUNNER_PL_SLOW_TESTS` from `ios/Tools/slow_tests.py`, which compares the branch with `origin/main` and names the groups whose paths it touches:

- `chart`: the fits over every bundled song in `ChartFitTests` and all of `ChartPlanPageHeightTests`; brought back by the chart fit, the chart component, the design tokens and fonts, `ChordKit`, the song, ink and sample models and the starter songs.
- `tuner`: the runs over every tuning and recording in `TunerFixtureTests` and `TunerInstrumentTests`; brought back by `PracticeAudio`, `ChordKit`, the tuner tests and their recordings.
- `imports`: the picture-only PDF in `SongImportTests` and the long scan in `PictureSheetTests`, which the full run leaves out, as it skips under the Thread Sanitizer; brought back by the importer, `ChordKit`, the song and CCLI number models and those suites.
- `pages`: `OpenWorkTableTests`, which opens every page that holds unsaved work in the whole app and meets it with every group and sign-in change; brought back by any change to the app or its models. Its check that no page is missing from the table is quick and runs every time.

The script holds the exact paths; a change to it or to `Support/SlowTests.swift` brings every group back.
A skipped test shows as skipped, not passed.
To run one by name, set `TEST_RUNNER_PL_SLOW_TESTS=all`.
`ios/Tools/gate_unit_tests.sh` picks the same way, and `tsan_unit_tests.sh` asks for `all`.
`python3 ios/Tools/test_slow_tests.py` tests the selection.

### Unit tests with no simulator

`sh ios/Tools/no_simulator_tests.sh test` runs the app's unit tests on the Mac with no simulator, for use while building (`AGENTS.md`, "Build and test"); the simulator run still comes before a merge and in the full run.
It uses [simless](https://github.com/abacusai/simless), which marks the app's iOS build as a Mac program, starts it hidden and runs the test bundle inside it.
The first run on a Mac fetches the one commit the script pins and builds it into `~/Library/Caches/praiselineup/simless`.

- It signs ad hoc, so it uses no signing identity and no keychain; the script fixes that mode, and refuses the app's permission questions so none shows on the Mac's screen.
- `.simless.json` holds the settings, and under `tests.simulatorOnly` each test that needs a simulator, with its reason: chart text widths, picture reading and how long it takes to start, purchases, the tuner's audio session, settings kept under a fixed name, code compiled for a simulator only, and songs read from iCloud Drive.
  `ios/Tools/check_no_simulator.py` fails a row that names no test or gives no reason.
- The slow unit tests always skip, since the settings that ask for them do not reach a unit test there; the script says so when the branch touches their code.
- A test that fails among the others and passes when run alone is reported as `flaky` and does not fail the run.
- On a busy Mac, macOS can hold a hidden app in the background band until the run ends with "timed out waiting for response".
  `ios/Tools/wake_test_apps.py` runs beside the tests and lifts this working copy's apps out of it.
- simless keeps its builds in `~/Library/Caches/simless`, at most 12 GB for all working copies together (`PL_SIMLESS_DISK_GB` sets another limit), where the least recently used go first.
  Each working copy has its own compile cache there, not simless's shared one, so its builds and cache go together.
  `no_simulator_tests.sh clean` stops this working copy's apps and deletes its builds, and a task's first run registers that to happen when the task closes.
- Run simless through the script, never `simless up` or `simless test all` by hand: those also build the packages' own tests, which leaves a copy of each package's module that later app builds read and do not renew, so the app stops compiling after a package changes.
  `clean` removes it.
- UI tests stay on a simulator: simless compiles a UI test target whole, and 46 of the 106 files of this one did not compile there in December 2026.

`python3 ios/Tools/test_no_simulator_tests.py` tests the script, the lifting and the list's check.
What a run costs beside a simulator's is in `docs/IOS-RUNS.md`.

Push a branch (AGENTS.md, "Pushing"): run the checks your change reaches (`docs/CI-CD.md`, "Checks run by hand"), commit, then `git push origin <branch>`.
The Swift code is formatted with swift-format and the rules in `.swift-format` (`xcrun swift-format format --in-place --parallel --recursive ios`), and `xcrun swift-format lint --strict --parallel --recursive ios` allows no finding.
`.git-blame-ignore-revs` lists the commits that reformatted code and fixed what the formatter flagged: run `git config blame.ignoreRevsFile .git-blame-ignore-revs` once in each clone so `git blame` skips them (GitHub reads the file by itself).
The sender opens the pull request, with a plain `Closes #<issue number>` in the text so GitHub links the issue.
`.githooks/pre-push` refuses any push whose remote is not `origin`, and takes only two kinds of ref there: a branch other than `main` and `release/*`, and new `refs/tags/v*` tags, which `ios/Tools/release.py upload` makes (`docs/RELEASING.md`); turn it on once in each clone with `sh scripts/set-up-clone.sh`, which also keeps the connection to GitHub alive while the hook works.
Once the project has the stage and proof checks, it also runs them on the newest commit of each pushed branch (`docs/CI-CD.md`, section 1).
`gate_unit_tests.sh` also fails, with status 65, when a test process died and xcodebuild exited 0 because its own restart passed.
`gate_unit_tests.sh` hands an `-only-testing` argument that names a package's test target (`-only-testing:DomainTests/PadTests`) to `ios/Tools/package_tests.py`, which runs it as a `swift test --filter` of that package on the Mac; a run that names only package tests copies no simulator and builds no app, and a run with no `-only-testing` argument runs every package's tests and then the whole `PraiseLineupTests` target.
`swift test` has no time limit of its own, so `package_tests.py` stops a run when one test has gone on for the allowance without finishing, as xcodebuild does.
No process of a stopped run is left: Swift gives its test program a process group of its own, so `ios/Tools/end_session.py` ends the whole session of the run, also when `package_tests.py` itself is stopped.
Each unit test run goes on its own copy of `PL-gate iPhone 18 Pro`, named `PL-gate run <the run's process id> iPhone 18 Pro` and deleted when the run ends, so every run starts with the app's data fresh; `ios/Tools/make_gate_simulator.sh` makes the simulator it copies the first time, on the lowest iOS runtime at or above 27.0 as `task_simulator.sh` picks it, so the full run's stages that clone it run on the same runtime as the tasks' simulators (a simulator on another runtime is replaced; the full run's iPhone UI stage has a base of its own, described with that run below): the unit tests run inside the app, and on a simulator another run uses at the same time, that run's own app can come to the front and leave this one in the background, where `ScreenAwakeTests` rightly finds auto-lock back on.
Run your own tests on another simulator.
`PlusTests` finish on a new simulator: they buy with the StoreKit test session's `buyProduct`, because `Product.purchase()` in the launch that first loads `Plus.storekit` asks to sign in to a sandbox Apple Account and waits, so `make_gate_simulator.sh` readies nothing before the simulator takes the gate's name.
The unit test run keeps the Mac awake while it runs (`caffeinate -i -s`): a run that starts while the Mac sleeps runs in the short wakes macOS takes for background work, where the idle-sleep assertion xcodebuild holds does not stop the Mac going back to sleep.
It lets go after two hours at most.

Versions, the change log, What's New text and release tags: `docs/RELEASING.md`; `python3 ios/Tools/test_release.py` tests `ios/Tools/release.py`, `python3 ios/Tools/test_release_changelog.py` tests which commits its change log draft and proposed version read, and `python3 ios/Tools/test_release_login.py` tests its release login (`release_login.py`) and the environment a one-tap run starts with.
`PL_REAL_CLONE_ARCHIVE=1 python3 ios/Tools/test_release.py RealCloneArchiveTests` also archives a clean clone of this repository with the real Xcode (unsigned, a few minutes, stand-in Infisical and Apple); it skips without the variable, so run it when `upload`'s clone path changes.

Dutch: `python3 ios/Tools/test_dutch_words.py` fails on a catalog entry with no Dutch, a user-facing Swift text that is not in the catalog, or a Dutch text that starts with a small letter (`docs/TECH-SPEC.md` section 10a).
Settings has a Language row that opens iOS's per-app Language page.


`python3 ios/Tools/secret_scan.py`, run by hand before a push, fails a change that adds a key, token or password.
It reads the lines each commit of the push adds (so a secret added and then removed in the same push is still found) and the names of added key files (`.p8`, `.p12`, `.pem`, `.env`), and it prints the first four characters of a finding, never the secret.
Secrets belong in Infisical.
If a finding is not a secret, put `secret-scan:allow` on its line or add `<rule> <fingerprint>` to `.secret-scan-allow`.
`python3 ios/Tools/secret_scan.py --all` audits the whole history; `python3 ios/Tools/test_secret_scan.py` runs its tests.
`praiselineup-backend` carries the same script.
`ios/Tools/check_presentations.py` fails a sheet or full-screen cover opened without `plSheet` or `plFullScreenCover`, and a page opened by a flag without `plPush` (see `Navigation.swift` below).

- `PraiseLineup/DesignSystem/Tokens` – tokens generated from the delivered CSS (`python3 ios/Tools/generate_tokens.py`), colour, spacing, motion and type helpers.
- `PraiseLineup/DesignSystem/Components` – the 35 design-system components.
  `PLListRow` (`Lists.swift`) draws its icon on a `PLRowTile`, a tile colour paired with a glyph colour that reads at 4.5:1 or better in light and dark: the accent with its glyph in text-on-accent for app features, dawn gold, warning and shout orange with a night glyph, and green-700, the sky group tile, red, danger and night-500 with a white one, and secondary (text-secondary) with a white glyph in light mode and a night glyph in dark mode.
  `PLCard` (`Core.swift`) casts the design's card shadow with its spread (`plShadow(_:in:)` in `Theme.swift`), as CSS draws it: SwiftUI's own shadow has no spread, and without it the soft layer reaches a heading 6 points above the card, where the audit's contrast check reads the heading on the shadow's gradient and fails it.
  The other shadows are still drawn without their spread.
  `PLListGroup` (`Lists.swift`) clips its rows as one composited group: with a clip layer for each text near a corner, a text can stay at 1x while a launch route's page settles its width, which the audit's contrast check reads on the iPhone Duo, where that width changes and a row's subtitle can go from one line to two.
  `PLFitRow` (`Forms.swift`) lays out the segmented control and the song dock so no label breaks a word: equal widths while every label fits, then each long label keeps the width it needs and the others share the rest, and when they cannot all fit on one line the segmented control stacks its options, the click bar's pills and, at the accessibility text sizes, the Library's filters go onto as few lines as hold each name on one line, two and two rather than three and one, and the dock shrinks its words.
  At the other sizes the Library's filters keep a row as wide as their words that scrolls sideways (issue #1119).
  `PLChordChart` (`ChordChart.swift`) draws a line that fits one row as whole segments and otherwise wraps it between words (`ChartLineWrap`, `PLChartLineLayout`), each chord staying over its syllable; a row with no chord leaves out the chord row, and a word breaks only when it is wider than the column, at a chord mark inside it, and a word, chord or note still wider than a row wraps inside it, so a chart cannot make its page wider than the screen.
  Where a chord is wider than its syllable and the next syllable of the same word follows it, a hyphen in `text-secondary` stands centred in the gap, so the word still reads as one (`SplitWord`, issue #1124); where two chords stand side by side between the syllables, one hyphen spans the room of both (issue #1143).
  The same rule runs in the fit's plan of a one-row line and of a wrapped one (`ChartFitter`, `ChartLineWrap`), which the chart draws as planned.
  Its columns sit side by side at equal shares of the width (`PLChartColumnsLayout`), the width `ChartFitter` fits a column to, and each is laid out at its share alone: in a row of flexible columns every wrapped line was also laid out at no width, which held about 8 MB more on an iPhone's two-column stage page and showed in the speed stage's peak memory.
  `ChartFitter` places lines with the same `ChartLineWrap` and will not fit a size that makes a word wider than its column.
  With Columns on Auto and Fit to screen on, `ChartFitter` takes two columns on every screen (three where the area is 900 pt wide or more and they give larger text), and one column where a word would break at the smallest size, a column would be under seven text sizes, one column needs fewer pages, or the second column would stay empty (`ChartFitTests`, over every bundled song on the song page and in stage mode on the measured screens).
  Stage mode follows a song set to 1 or 2. A size set with A+ stops at the same limit, and the Display sheet shows the size the chart draws.
  `PLWholeWords` (`Core.swift`) is text for narrow places, a list row's title and subtitle where they are the app's own words (`wholeWords`, on the Notifications page), the song rows, the post card's lines, the tempo panel, the click bar's pills and caption, a singer's song details and a drummer's song title in stage mode, the iPad sidebar's section and group names and the title of Settings' Stage mode row: at the accessibility text sizes it breaks only between words, and a word wider than its line scales down to fit.
  `PLBesideOrUnder` (`Forms.swift`) keeps two views on one line where they fit and otherwise puts the second under the first, for the Schedule's rows, the tempo panel's Tap and stage mode's top bar, and for a singer's key and footer and a drummer's tempo there at the accessibility text sizes.
  At the accessibility text sizes `PLTempoPanel` (`Music.swift`) puts the tempo's words under the number and its buttons and lets the chips and the team buttons take more lines, so no word breaks, and `PLMetronomeBar` there puts the beat lights and caption under the play button and tempo, at the bar's whole width (issue #1102).
  On the song page the floating click bar scrolls once it is taller than the chart less the practice loop's controls, as on an iPhone turned sideways at the largest sizes.
  `plSheet` (`Navigation.swift`) presents every sheet, and in it a press that turns into a scroll of the sheet's list, or into a drag through that list that makes the sheet taller, ends without acting, as on a page: SwiftUI cancels a button's press when a page's list starts scrolling but not in a sheet (iOS 27.0), so the sheet's `ScrollEndsPresses` cancels it there (#969).
  `plSheet` and `plFullScreenCover` also give the presented content the objects its presenter has in the environment (`PLPresentationCarry`): an iPad app running on a Mac presents a sheet or full-screen cover without them, and a panel that reads one, such as Add song reading `Store`, stopped the app (PLS-922).
  `PraiseLineupApp` and `RootView` each add a layer with the objects they put in the environment, and a place that puts an object there that a sheet or cover below reads adds a layer of its own.
  No simulator shows this fault, so `ios/Tools/check_presentations.py` fails a plain `.sheet(`, `.fullScreenCover(`, `.popover(` or `.inspector(` outside `Navigation.swift`.
  `plPush` (`Navigation.swift`) opens a page over the one on screen by a flag, as Edit setlist and Edit as text do.
  With SwiftUI's own `navigationDestination(isPresented:)` both pages were redrawn over and over until SwiftUI had worked out, on a background queue, how to compare the new one, which froze the app on a busy device; `plPush` hands SwiftUI the same value on every redraw (issue #1434).
  The same script fails `navigationDestination(isPresented:)` outside `Navigation.swift`.
- `PraiseLineup/DesignSystem/Fonts` – Newsreader Medium (display and wordmark, plus scripture italics), Figtree and JetBrains Mono with their SIL OFL texts.
- `Packages/ChordKit` (a local Swift package, `ios/Packages/ChordKit/Sources/ChordKit`; the app, the share extension and the unit tests link it) – note spelling, chords, letter-true transposition, capo shapes and the ChordPro parser/writer.
- `Packages/ChordDiagrams` (a local package that uses ChordKit; the two shape files are package resources read through `Bundle.module`) – guitar and ukulele shapes compacted from chords-db (MIT, `Packages/ChordDiagrams/Sources/ChordDiagrams/chords-db-LICENSE.txt`; regenerate with `python3 ios/Tools/generate_chords.py guitar|ukulele <chords-db>/lib/<instrument>.json <chords-db>/LICENSE`), then corrected and extended by `python3 ios/Tools/patch_chords.py <chords-db master>/lib/guitar.json <chords-db master>/lib/ukulele.json` (PLS-463; safe to run twice, `--check` changes nothing; it drops fingerings that sound notes outside their chord, adds the 5, add11, sus2sus4 and maj7sus2 kinds and the missing major and minor slash chords on guitar and a power chord on ukulele, works out finger numbers, and fails when any fingering sounds the wrong notes; the fixes are listed in `ios/Tools/chord_fixes.json`), and the piano keyboard worked out from each chord (`PianoChord.swift`).
  `ChordKit`'s `ChordQuality.swift` reads a chart's quality text (brackets, `ma7`, `m7♭5`, `6/9`, `Δ`) into the chord's notes for all three instruments; `ChordShapes.lookup` shows a fingering only when it sounds every required note and none outside the chord.
- `Packages/Domain` (a local package, `ios/Packages/Domain/Sources/Domain`; the app, the share extension and the unit tests link it) – the song model,
  - the sample church's eight songs (`SampleGroup.songs`, the first starter songs: since PLS-445 they are archived in the library, `SampleGroup.retired`, so no list offers them while the sample Sunday and any setlist or lineup that uses one still plays them; a lineup that uses one in a church on the server makes it an ordinary church song) and the starter library of `StarterLibrary.json` (1182 public-domain, CC BY 3.0 and CC BY 4.0 charts: the 105 of PLS-341's approved list, the 4 of PLS-724, the 290 of PLS-708's batch 1, the 292 of its batch 2, the 10 of PLS-726, the 389 of PLS-708's batch 3, the 87 of its batch 4 and the 5 of PLS-725 that became free on 1 January 2027, loaded by `StarterLibrary.swift`; `SampleGroup.allStarters` is the starter library and `SampleGroup.bundled` every song the app carries; hidden from every list until the Songbook switch in Settings is on; it is off until set, except that choosing Just me turns it on when it was never set (`startJustMe`, PLS-435; test launches start with it off) while the `first-songs` switch is off; with it on, a new Just me start leaves it off and the person picks Songbook songs into their lists (`songbookPicks`, `Domain/FirstSongs.swift`, PLS-923), and it follows the sign-in through `GET/PATCH /me` `showStarterSongs`, a change that could not be sent waits for the person who made it and goes at their next restore or sign-in, never to somebody else's account, and a Just me player's switch goes to the account when they sign in (`handStarterSongs`); a Sunday or setlist still finds them by id; `-showStarterSongs 1` sets it for a run and tests that read starter songs from a list launch with it),
  - the sample team and schedule (`Schedule.swift`),
  - the team feed (`Team.swift`: posts and the leader's announcements, which never expire, and the invite code),
  - the lineup (`Lineup.swift`: a service's songs in order, each with its own key, tempo, time and note for that Sunday, the script note and a reference link; `Store/Store+Lineup.swift` plays a lineup song as the lineup says while the song in the library keeps its own key and tempo),
  - the song editor's draft (`SongEditorDraft.swift`: the chart as typed, the credits and tags lifted from its directives and written back above it on save),
  - song tags (`ChordKit/SongTags.swift`, the Song-dependent parts in `Domain/SongTagsOfSongs.swift`, PLS-330: each tag a ChordPro `{tag: ...}` line in the chart, compared without case or accents, and the Library's tag filter) and, in `PraiseLineup/Store`, the church store (`Store` and its extensions: songs, per-song preferences, team tempo, ready marks, who this person is, the leader's assignments, lineups, song revisions, the feed) saved to Application Support.
- `PraiseLineup/Import` – the SongSelect PDF reader (PDFKit text layer to chart, chords over their syllables), the readers for ChordPro, OnSong, plain text, Word (.docx), RTF, any other PDF chord sheet with selectable text and pictures (read on the phone, then checked on a page showing the picture beside the chart; Add song's Import a chord sheet also offers Photos, and Scan with the camera, `Screens/Library/DocumentScanner.swift`, whose pages scanned together are one song) of chord sheets (PDF or image files, read by `PictureSheet` with Vision text recognition, each chord kept over its words) (all through the pasted-chart reader; a sheet needs no CCLI number, copyright line or key, and a missing title is the file name), and the import model: one song per CCLI number, the review of what will be saved and what could not be read.
- `Packages/PracticeAudio` – the metronome: sample-accurate scheduling on an `AVAudioEngine` with a player node pair for each voice (`DrumKit` makes the click, kick, snare, hi-hat, side stick, shaker and drumsticks in code; `MetronomePattern` holds each sound's hits per time signature and counts 6/8 as two big beats), a sound choice and volume kept on the phone, count-in, tap tempo; stage mode's pad (`PadSound` makes a soft loop in code on a key's root with its fifth and octaves and no third, `PadEngine` loops each key on a player node of its own, `PadMix` fades one key across to the next on an equal-power curve, and `PlaybackSession` lets the audio session go only once the click, the pad and any microphone listen are all done); the tuner (YIN pitch detection on 2,048-sample windows from a microphone tap, asked for only when the Tuner page opens).
  The Play along tool (an own-audio player) was removed in PLS-890; `PlayAlongLeftovers` deletes the Audio folder and the `playerFile` setting once at launch.
- `PraiseLineup/KeyFinder` – FFT analysis to find a recording's key: analyzes the song chart in all 12 keys and scores each against the microphone input or an audio file (`KeyFinder`), shows the three best matches on a sheet (`KeyDetectionSheet`), and saves the chosen key when the user taps one.
  Audio files are imported from the Files app (MP3, M4A, WAV, AIFF).
  Microphone input is asked for only when the user taps Listen for the first time; a cancelled permission offers a file picker fallback (`KeyDetection`).
- `Packages/Domain/Sources/Domain/GroupWords.swift` – the words that follow a group's kind (church or band, PRD 7.7): the first page's title, the key badge, the feed prompt, the Library chip; a band never reads CCLI, SongSelect, devotion, prayer or Sunday.
  `AccountModel.createBand` starts a band from a name and a part, with no country and no CCLI licence; a group saved or served before bands decodes as a church.
- `PraiseLineup/Account` – real sign-in against the server (backend piece 5): `APIClient` (bearer token, ISO 8601 dates, the server's `reason` as the message), `AccountModel` (Sign in with Apple, sending Apple's identity token, a nonce and the authorization code to `/auth/apple` for the server to check and keep for account deletion, create church, join by code or link, hand-over, leave, Delete my account, restore on launch; the church admin renames the group (`PATCH churches/{id}`) and removes someone (`DELETE churches/{id}/members/{userID}`) from Settings, task PLS-47; every answer is saved in the church store as an `AccountSnapshot`, so the app opens signed in and shows the church offline), the Keychain for the session token, `AppleSignIn` and `GoogleSignIn` (Google's page in the system's web sign-in sheet, PKCE and no SDK, sending Google's ID token and the nonce to `/auth/google`; task PLS-172).
  Every place that signs in opens one sheet, `Screens/FirstRun/SignInSheet.swift`, with Sign in with Apple first and Sign in with Google under it; a build with no Google client id goes straight to Apple's sheet.
  The server is `ServerConfig.testServer` in Debug builds and `ServerConfig.liveServer` in Release builds (both Cloud Run, europe-west4); `-plServer <url>` overrides it.
  `PraiseLineup.entitlements` (Debug) holds Sign in with Apple and the test server's associated domain for invite links, `PraiseLineup.Release.entitlements` the same with the live server's; the project is signed with team `GS774V78F4` (the captain's individual membership) and the entitlements also hold push (`aps-environment`, development); a device build needs the phone registered once (`xcodebuild ... -allowProvisioningUpdates -allowProvisioningDeviceRegistration`).
  Each server serves Apple's `/.well-known/apple-app-site-association` for that team.
  The church name, team, role and members come from the server.
- `PraiseLineup/Sync` – the offline store with an outbox (backend piece 6).
  With a church on the server, every edit is saved in the church store first and queued as an `OutboxOp` naming what changed (a song, a Sunday's lineup or roles, a ready mark, a "Can't make it" notice, a post, a removed date, a song deletion, or a leader's Keep or Remove on a reported post, sent as the report resolved); the body is built from the store when it is sent, so repeated edits go as one.
  An edit made while its marker is being sent queues it again, because that request was built before the edit.
  `SyncEngine` sends the queue in order, then makes one `GET churches/{id}/changes?since=` call and merges the answers (`SavedState+Sync.swift`; anything still queued wins over the server's copy); a full refresh also reads the members, the list of this person's groups with their role in each, the starter library, the team feed and the blocks, and for a leader who cannot make each published date and the open reports on the group's posts (`GET churches/{id}/reports`), which Members lists one post a row.
  When each kind of round runs is in `docs/TECH-SPEC.md` section 6. Offline or a server fault keeps the queue; a refusal (403, 404) drops that change and Settings says so.
  New songs, Sundays and posts get a local id that becomes the server's id after the first send; a bundled starter hymn becomes a church song the first time a lineup uses it.
  A new song's or Sunday's first save carries a key of its own, kept until the server answers, so a save sent again after the 20-second timeout or a kill leaves one church song or one Sunday; when the server's answer is older than what the phone has, the phone's words go as an ordinary change.
  `currentSongID` says what an old song id goes by now, so the lineup editor's song sheet, the song chart and the song editor survive the rename while they are open; a local id a later song has taken names that song.
  A stale song edit (409) keeps both versions as revisions and asks "Keep theirs / Use mine", or "Let it go / Bring mine back" when a leader removed the song meanwhile (`docs/TECH-SPEC.md` section 6).
  Drawings on a song's chart go as song notes, one note a layer (`OutboxOp.ink`; `docs/TECH-SPEC.md` section 9 item 11): made once, patched on each change, deleted when erased, taken over when a first send's answer was lost, brought back on this person's other devices through `/changes`, and a leader's shared drawing reaches the team the same way, with tombstones when it is unshared.
  Not synced yet: typed song notes (the app has no notes screen), auto-scroll (device only), blocks beyond the feed, drawings on a Plus owner's own songs.
  Without a church (sample data) nothing is queued.
  A person's away dates (PLS-327) are theirs, not a group's, so they go outside the outbox: the whole list, sent with `PUT me/away` after the queue (`docs/TECH-SPEC.md` section 6).
  Stage mode and This Sunday read only the store.
- `PraiseLineup/Diagnostics` – crash, hang, launch and disk-write reports from MetricKit for our own server (`POST /diagnostics`, anonymous, only while signed in; see TECH-SPEC section 14).
  `PraiseLineup/PrivacyInfo.xcprivacy` is the privacy manifest: crash and performance data not linked or tracked; name, user ID and user content linked to the person (signed in only) and not tracked; plus the user defaults, system boot time and file timestamp reasons.
  `ios/Info.plist` has `ITSAppUsesNonExemptEncryption` set to false, answering App Store's encryption export question in advance.
- `PraiseLineup/Notifications` – push and Calendar (backend piece 7).
  `NotificationSettings` mutes five kinds (lineup published, rota changes, day-before reminders, announcements, team posts) on the device; `PushModel` asks permission from Settings > Notifications, gives the server the phone's token and muted kinds (`PUT devices/{token}`, `DELETE` on sign-out, queued until the phone is online when it fails, and only then is the old session ended; `PushDevice.after` is the one function that moves this registration, `PushDeviceTests` drives it), hides a muted push's banner while the app is open, runs a sync round when any push arrives and opens the screen the push is about on a tap, in the group it names (`PushDestination`; TECH-SPEC section 11 lists where each kind opens).
  `PushOpensUITests` taps each with `-plOpenPush <payload JSON>`.
  The server keeps `muted` for each phone and sends it nothing of a muted kind, so a muted kind stays silent while the app is closed too.
  Church events: `CalendarSync` is Add my services to Calendar, for every group on the server (TECH-SPEC section 11 has its rules).
  `-plRoute notifications` opens the page.
  `ReminderSongsFile` writes the song titles the `PraiseLineupNotifications` extension uses to name a day-before reminder's songs (TECH-SPEC section 11).
- `PraiseLineup/Store/Store+Groups.swift`, `Screens/Groups` – several groups (PRD L): every group is held the same way (`SavedState.groups` of `ParkedGroup`, whose `GroupRows` is the one list of what a group owns, emptied only by `SavedState.clearRows`) and `openGroupID` says which is open, so `open(group:)` moves that id and no row, Home (`LineupScreen`) lists every group's dates soonest first, with an Earlier list of past dates and All earlier dates (`EarlierDates.swift`; the end of Schedule for one group), each opening a read-only date page, Groups (`GroupsScreen`) lists the groups and Start a group (a sheet that asks band or church team; `PlayWithOthersCard`, shared with Practice and Groups for a Just me player) and Join with a code, the Library lists a library for each group (and one for the person's own songs, listed only while they have one and named as they choose, Mine by default: `LibraryName.swift`, `LibraryNameSheet`), Add song asks that library or a group the person leads, and Leave (`LeaveGroupSheet`, on Members) takes the group's songs, dates and feed off the phone and keeps the person's own songs.
  Who is signed in and which group is open is one value, `Session` (`Account/Session.swift`, held by `SavedState.session`; `SessionTests`): when the server ends a session the open group stays under the person and every group hides until the same person signs in again (a different person's sign-in drops them), and a failed read of the groups stays `loadingGroups` with a Try again on first run.
- `PraiseLineup/App`,
  - `Screens` – the adaptive shell (iPhone tabs, iPad sidebar, which sets each icon above its section name at the larger accessibility text sizes so no name breaks across lines, and keeps each section's and group's name's words whole, a word wider than the sidebar scaled down to fit, as Dutch's Bibliotheek, Gereedschap and Instellingen are from accessibility XL; a drag that starts on a row scrolls it, so at those sizes, where the rows cover the sidebar, the name card at its foot comes into view),
  - first run (Welcome, which scrolls where its words do not fit the screen, as at the largest text sizes on an iPhone, so its headline, description and buttons keep every word whole, and whose status bar draws light on its dark green page whatever the app's look, while the pages after it leave the bar to the app's look, and Join; which page is up, and the one way out of it, is a single value, `Domain/FirstRunFlow.swift` (`FirstRunFlow`, held by `RootView`; the screens send it events and `FirstRunFlowTests` drives every move): a group the server made that this phone could not load stays on its own page with Try again, `AccountModel.madeGroup` keeps it so the same create request (kind and trimmed name) loads it again instead of sending a second one, an invite link opens Join from inside the app too and replaces the code on an open Join, and Back from Join, or first run closing, forgets the code; the Join page's `Screens/FirstRun/InviteCodeField.swift` is a UIKit text field that takes the code's shape inside the keystroke, because a SwiftUI field rewritten afterwards loses any key typed during the rewrite),
  - This Sunday with the lineup and the Schedule (`Screens/Lineup`; the team's avatars share a line with the count and Edit team while the count keeps its longest word whole beside them, a bigger team's avatars wrap on lines of their own above the other two, at the accessibility text sizes each goes on its own line, so no team sets the page's width, at the same sizes the Reference link's address goes under its words, and at the largest the ready ring sits above its words, Edit lineup under the heading and each song row's key and ready mark under the song, so no word breaks; on the Schedule, Add service, each service's Edit or You're on and each role's person go under the words beside them where they do not fit on one line, for the same reason; at the two largest text sizes on an iPhone the leader's assign sheet moves its caption to the end of the list, under the roles, and keeps Save and notify team fixed below, so the footer is not cut and the list keeps its room; the leader's lineup editor, `LineupEditorScreen.swift`, orders the songs, sets each one's key, tempo, time and note for that Sunday, the script note and a link, and publishes;
    - every edit is saved at once, as a draft or, on a published setlist in a group on the server, as an edit the team does not see until the leader publishes (the Edited badge, TECH-SPEC section 6); at the three largest text sizes on an iPhone a song's sheet moves its caption to the end of the list and keeps Save for this Sunday fixed below on the lines it needs; on an iPad the sheet moves its caption there wherever the footer's half of the sheet is too short for it whole, as on its side with the keys up at the larger accessibility text sizes, and brings it back once the keys go down and the footer has the room; on an iPhone on its side with the keys up, at every text size, Save moves beside the title, or into its place where the two do not fit on one line, and the caption waits for the keys to go down, so the note keeps its room; past the default text size on an iPhone Song's own goes under the tempo where the two do not fit on one line),
  - stage mode (`Screens/Stage`: the lineup full screen from the store, the right 70% of a tap forward and the left 30% back, pedal keys through a UIKit responder, Hold to exit with Offline ready under it where the two do not fit on one line (a follow-the-leader pill takes Offline ready's place while it shows, `LeaderFollow.swift`, TECH-SPEC section 10), the drummer's locked tempo panel, on a page that scrolls on an iPhone at the accessibility text sizes, upright or on its side, with the song's title whole, and at every other text size on an iPhone on its side, where a large one keeps the panel beside the chart; a singer's page scrolls at the accessibility text sizes too: the chart keeps above the footer, the song's position, title and note stay whole, and a tap, swipe or pedal forward brings in the rest of the chart before it turns the page; on the iPhone Duo's cover display the page takes the strip the system keeps down the right edge for the hidden status bar, with the top bar kept out of the strip and the scrolling page stopping below the camera),
  - the Library,
  - Add song: two menus, Import a chord sheet (Files, Photos, Scan with the camera, and Paste, the system Paste button, which takes text into a new editor or a picture or PDF into an import) and Create a song (Write it, Combine songs); Write it is one editor for both notations: the chart box keeps the text as written and the chart is always `Packages/ChordKit/Sources/ChordKit/ChordsAboveWords.swift` then `ChordPro.parse` (`Domain/SongTextReading.swift`) (the song editor, `Screens/Library/SongEditorScreen.swift`: ChordPro with a live preview, the required credits (title, writers and copyright line for a new song; an edit asks only for the credits the song has, so a sheet imported without writers or a copyright line still saves), key, tempo and time, and the revision history with Restore; the chart's text field, the beats per chord card a row at a time, the preview's chart a section at a time and the revision history are views of their own in `SongEditorScreen+Parts.swift`, each drawn again only when what it shows changes, so a key typed into the chart of a long song redraws only the line and the section it changed, a key in the title none of them, and a key in the other credits only the preview's last section, which shows them; the leader's Edit on a church song's chart opens the same editor),
  - Import (Files, Photos, Scan, Paste) and its review,
  - Combine songs,
  - the song chart with its dock and sheets (Mark ready under the chart only on a song opened from This Sunday, not from the Library; while the click plays its tempo bar floats over the chart, so the chart keeps its fit, and hides 3 seconds after the count-in or the last touch on it, leaving the tempo and the beat on the Click button, which brings it back; a drummer's tempo panel folds by the same rule into a strip of the beat blocks, the tempo and stop, with the chart fitted above the strip; with VoiceOver on neither hides by itself),
  - Tools (metronome, tuner),
  - a group's page (feed, the same schedule, members),
  - Settings.
  The Design system gallery is not in Settings: it lists there only when a run is launched with `-plDesignSystem 1` (the accessibility tests do), and `-plRoute gallery` still opens it.
  `App/Connectivity.swift` watches the network path for the Offline banner.
  `App/ScreenAwake.swift` turns auto-lock off while the app is on screen, stage mode included, and leaves it to the system once the app goes to the background.
  On an iPad rotated after launch, once any keyboard has been up, UIKit goes on reporting one that is not there, so the sidebar, the song chart, stage mode and every sheet and screen without a text field ignore the keyboard area, the screens through `plScreenBackground`; a sheet or screen with a text field passes `takesTyping: true` to `plSheet` or `plScreenBackground` to keep it, and that screen's background still reaches the bottom of the screen.
  New post also passes `followsKeyboard: true`: its height stops below the system sheet's two top floors, so it opens at one place however the iPad came to be on its side.
  Where that leaves it under 255 points (an iPad mini on its side) Post moves up beside the title and the gaps close, so the field still shows in full above the keyboard.
- `PraiseLineupTests` and `PraiseLineupUITests` – the unit and UI suites.
  What each suite checks is the comment at the top of its test file in `ios/PraiseLineupTests` and `ios/PraiseLineupUITests`.
  The unit test files sit in folders that mirror the top folders of `ios/PraiseLineup` and of the packages (`Account`, `Sync`, `Screens`, `Domain` and so on); the helpers the tests share sit in `Support`; `Contract`, `Fixtures` and `PushPayloads` stay at the top of `PraiseLineupTests`, where the tests and `sync_contract.sh` read them.
  A test that needs only a package, and the packages below it, sits in that package's own test target (`ios/Packages/<name>/Tests/<name>Tests`) and runs with `swift test` on the Mac; a test that needs the app (`@testable import PraiseLineup`: the store, a screen, the app's sample data or a helper in `Support`) stays in `PraiseLineupTests`.
  A new unit test is written in Swift Testing, with `@Test(arguments:)` where cases repeat, when the code needs no main actor.
  Main-actor code is tested in XCTest or in a `.serialized` Swift Testing suite: Swift Testing starts tests together, and each test's time limit runs while it waits for the main actor.
  `ios/Tools/check_test_actors.py` (tested by `test_check_test_actors.py`) fails a unit test file that uses XCTest and has no main-actor test; the files written before the rule are on `ios/Tools/known_findings.tsv`.
  A unit test that spreads work over the cores uses `BoundedParallel` (`Support`), which takes no more processors than the run declared with `task_simulator.sh run --processors` (the script passes the figure on as `TEST_RUNNER_PL_TEST_PROCESSORS`), 4 when it declared none, and always leaves two cores free: `ios/Tools/check_test_fanout.py` (tested by `test_check_test_fanout.py`) fails one that calls `concurrentPerform` itself, since it stalls the UI tests on every other simulator of the Mac.
  `ios/Tools/check_folder_order.py` (tested by `test_check_folder_order.py`) fails a new reference from a folder of `ios/PraiseLineup` to a folder above it in the order in `docs/ARCHITECTURE.md` ("Folder order"); the references from before the rule are on `ios/Tools/known_findings.tsv`, per file, and `python3 ios/Tools/check_folder_order.py --report` counts them for each pair of folders.
  `ios/Tools/check_doc_facts.py` (tested by `test_check_doc_facts.py`) fails a code span in a document that names a path, a test class or method, a `-pl` launch argument or a `PL_` setting the tree lacks.
  `ios/Tools/doc_blocks.py` (tested by `test_doc_blocks.py`) writes the generated lists in the documents (`--write`) and fails when one differs.
  The misses from before the rules are on `ios/Tools/known_findings.tsv`.
  The UI suites also include four screenshot harnesses.
  Suites that need set-up:
  - `MicrophoneListenUITests` listens through the Mac's microphone, so it runs only with `TEST_RUNNER_PL_LIVE_MICROPHONE=1` and skips otherwise.
  - `PushDeliveryUITests` runs on request and needs `PL_PUSH_SERVER` (`TEST_RUNNER_PL_PUSH_SERVER` for `xcodebuild`), a server that has Apple's key.
  - `OwnerAdminUITests`, `LicensedCatalogUITests` and the catalog key test of `SyncLiveTests` run with `TEST_RUNNER_PL_OWNER_ID=<test id>` through `ios/Tools/with_local_server.sh`, which starts the server with `OWNER_APPLE_USER_ID=test:<test id>`; the catalog ones need a server that has the catalog routes.
  - The unit suites that read the church's real SongSelect folder take its path from `PL_WORSHIP_CHORDS` and skip where the folder is absent or the run cannot list it within 30 seconds (macOS has not allowed it iCloud Drive), as does `ScanChordSheetUITests` for the Other Sources folder. `RealSheetFoldersTests` fails on the owner's Mac where either folder has moved.
  The Shortcut and widget: see the comment at the top of `StageShortcutTests.swift`.

The project uses folder-synchronised groups: add a file to a folder and it is in the target.

Four folders of logic are local Swift packages under `ios/Packages/` (item 5 of PLS-1091, step two, and issue #1262), each in Swift 6 language mode for iOS 27 and macOS 27 with the default isolation (nonisolated) the code was written for: `ChordKit`, `ChordDiagrams` (uses ChordKit), `PracticeAudio` (uses ChordKit) and `Domain` (the models and rules; uses ChordKit and PracticeAudio).
The compiler refuses a reference from a package to the app or to a package above it, and `Domain` imports no SwiftUI, UIKit or PencilKit: the views that drew its types (the pages on a draft, the ink's PencilKit drawing, the profile photo crop, the launch's data root) sit in the app.
The app and the unit tests link all four; the share extension links ChordKit and Domain, in place of the files it once listed by hand; the widget and the notifications extension compile none of their files.
What the app uses is `public`; each package has a test target of its own (`ios/Packages/<name>/Tests/<name>Tests`) that `swift test` runs on the Mac with no app and no simulator, since each package also builds for macOS (`PracticeAudio`'s audio session calls are iOS-only).
The tests that need the app stay in `PraiseLineupTests` (folders `ChordKit`, `ChordDiagrams`, `PracticeAudio`, `Domain`) and read the packages with `@testable import`.
The starter songs (`StarterLibrary.json`, 2 MB) are a resource of the `Domain` package's second target, `StarterSongs`, read through `Bundle.module`: Xcode copies a package's resources into every target that links it, so the share extension, which links `Domain` alone, carries no copy; the app and the unit tests link `StarterSongs` too, and `ios/Tools/check_archive.py` checks the archive holds them.
Its third target, `SongForms`, makes up a song of every form for the round-trip check; a new header line, key name or chord kind is in its songs without a new test, and the app does not link it.
Add a file to a package under `ios/Packages/<name>/Sources/<name>/`; a package's own files are in the package, the design system and the screens stay in the app target, so hot reload (stoke), which reloads the one module `PraiseLineup`, is meant to reload only the app's files; `wait` answers 2 (rebuild needed, "not part of the hot build") for a package file, `Domain`'s models and rules included, so run `hot_reload.sh start` again after changing one.

Build configurations: Debug (tests and development), Release (the archive for the store) and Speed (the full run's speed stage's own: Release's optimisation plus the compile condition `PL_SPEED`, which the archive never sets).
Test set-up is compiled by configuration: the seeds that fill the store for a picture or a test (`seedTwoGroups`, `seedLargeChurch`, `seedGroupEvents`, `seedEarlierDates`, `seedLastUsed`, `seedRehearsalSetlist`, `seedAway`, `seedPractice`, `seedAppleMusicLink`, `seedSharedInk`) and the stand-ins `DemoCover`, `DemoSpotifyWeb`, `DemoRemote`, `DemoAppleMusic*` and `FakeStorefront` exist only under `#if DEBUG`, except the two-group and large-church seeds, which also exist under `PL_SPEED` for the speed stage (`#if DEBUG || PL_SPEED`).
`ios/Tools/check_archive.py` fails an archive whose binary or dSYM holds one of those names.
`AppDependencies.make()` (`App/AppDependencies.swift`) reads `LaunchState` and `LaunchRoute` once at start-up, builds the store, models and services (live or with a test's stand-ins), and gives each type what it needs (a property, a constructor argument or an environment value such as `\.songLaunch`); no file outside `App/` reads `LaunchState`, `LaunchRoute` or `CommandLine`, and `PraiseLineupApp.init` only calls it.
A few settings outside `App/` (`-plDataRoot`, `-plServer`, `-plAnalyticsEcho`, `-plScan`, `-plDesignSystem`, `-plTiming`) are still read from user defaults where they are used.
`ios/Tools/check_settings_reads.py` (tested by `test_check_settings_reads.py`) fails a new `UserDefaults.standard` or an `@AppStorage` on the standard defaults, which a UI test's data root does not hold: read a saved choice or a new launch argument through `DataRoot.defaults`, or take the `UserDefaults` as a parameter.
The uses from before the check, most of them launch arguments, are on `ios/Tools/known_findings.tsv`, per file (`--all` lists them).

The launch arguments the app code names (what each does is in the comment beside it, in `ios/PraiseLineup/App/LaunchState.swift` and the files that read it):

<!-- generated:launch-arguments by ios/Tools/doc_blocks.py; run it with --write -->
- `-plAnalyticsEcho`
- `-plDataRoot`
- `-plDesignSystem`
- `-plIdentity`
- `-plImport`
- `-plImportLineup`
- `-plImportSave`
- `-plOpenLink`
- `-plOpenPush`
- `-plPayments`
- `-plRoute`
- `-plScan`
- `-plServer`
- `-plSilentAudio`
- `-plSmoke`
- `-plSmokeShots`
- `-plState`
- `-plStore`
- `-plSwitchesOn`
- `-plTestName`
- `-plTestSignIn`
- `-plTiming`
- `-plTimingReadout`
- `-plTimingServices`
- `-plTimingStore`
<!-- /generated:launch-arguments -->

The UI test classes in `ios/PraiseLineupUITests`:

<!-- generated:ui-suites by ios/Tools/doc_blocks.py; run it with --write -->
- `AccessibilityAuditTests`
- `AppStoreScreenshots`
- `AppleMusicStripUITests`
- `BandUITests`
- `ChartEditUITests`
- `ChartStateScreenshots`
- `ChordDiagramUITests`
- `ChordLightsUITests`
- `ChordTimingUITests`
- `CrashReportsTests`
- `DeviceWordsUITests`
- `EditorScreenshots`
- `EditorUITests`
- `ElementWaitUITests`
- `FirstRunUITests`
- `FirstSongsUITests`
- `FixedDateUITests`
- `GigUITests`
- `GroupEventsUITests`
- `GroupsUITests`
- `ImportReviewUITests`
- `InkUITests`
- `JustMeUITests`
- `LaunchContractUITests`
- `LibraryHomeUITests`
- `LicensedCatalogUITests`
- `LightThemePickerUITests`
- `LineNoteUITests`
- `LineupServerGroupUITests`
- `LineupServerTests`
- `LineupStageUITests`
- `ListenStripUITests`
- `LostGroupFormUITests`
- `MetronomeSoundUITests`
- `MetronomeToolUITests`
- `MicrophoneListenUITests`
- `NewReleasesUITests`
- `NotSentUITests`
- `NotificationSettingsUITests`
- `OpenSongUITests`
- `OwnerAdminUITests`
- `PadChartColumnUITests`
- `PadLibrarySearchUITests`
- `PerformanceUITests`
- `PlusUITests`
- `PracticeLoopUITests`
- `PushDeliveryUITests`
- `PushOpensUITests`
- `RolesUITests`
- `RotatedPadUITests`
- `SameNameUITests`
- `ScanChordSheetUITests`
- `SetlistPlaylistUITests`
- `SettingsRowsUITests`
- `ShareFromSafariUITests`
- `SheetPressUITests`
- `ShotComparisonTests`
- `ShotLaunchTests`
- `ShotLooksTests`
- `SidebarSelectionUITests`
- `SingerKeysUITests`
- `SongChartUITests`
- `SongOrderUITests`
- `SongProgressUITests`
- `SongTagsUITests`
- `SourceFilterUITests`
- `SpotifyAttributionUITests`
- `StageModeUITests`
- `StarterSongsUITests`
- `SundayStageScreenshots`
- `SundayUITests`
- `TaglineAndVerseUITests`
- `TeamFeedUITests`
- `TeamToolsScreenshots`
- `TodaysPracticeUITests`
- `TunerPickerUITests`
- `TunerUITests`
- `TwoDeviceJourney`
- `UITestCase`
- `UnsavedLibraryUITests`
- `WelcomeSignInUITests`
- `WelcomeStatusBarUITests`
<!-- /generated:ui-suites -->

Launch arguments (used by tests and screenshots): every Debug launch with `-plDataRoot` or `-plRoute` (all the UI tests) and no `-plTestSignIn` reads a fixed clock, Wednesday 11 November 2026 at 09:00 running on from launch (`PLClock`), so seeded dates and what is coming or past do not move with the day the suite runs (a server-signed-in launch keeps the device's clock, since the server stamps its own dates); `-plState groups=2` seeds Ruth Jansen, a drummer in New Life Church and The Wanderers (a band), with no server behind her and sync off, for Home, Groups and the group chips in the Library; with `earlier=1` it adds three past Sundays and a past gig for Home's Earlier list, and `lastused=1` after it makes her the church's leader with a song in the third-last Sunday, for the setlist editor's Last used marks, and `large=400` adds a big church for the speed tests (`Store+LargeChurch.swift`);

- `-plTestSignIn <id>` (with `-plTestName <name>`; Debug builds only) signs in through the test server's test-only sign-in instead of Apple's sheet or Google's page; the sign-in sheet then offers both buttons, each reaching that sign-in, and the device records the button tapped for Settings, and `-plOpenLink <url>` opens an invite link as if tapped.
  `-plDataRoot` also keeps the session token in a file in the root, not the Keychain.

- `-plRoute sunday|schedule|lineup-editor|stage|library|tools|tools-<metronome|tuner>|team|team-<feed|schedule|members>|settings|profile|library-looks|notifications|gallery|gallery-<group>|song-<id>|lineup-song-<id>|song-editor|song-editor-<id>|combine|import|welcome|join` opens a page directly (`lineup-song-<id>` opens the song from This Sunday, as the lineup plays it); song ids are `holy`, `fount`, `vision`, `well`, `grace`, and `ccli-<number>` for an imported song.
  A routed launch skips first run as the leader (Anna Visser); `-plIdentity member` makes it Daniel Bakker.
  Without a route, an app that does not yet know who this person is shows Welcome.
- `-plImport <path>|<path>` reads those song files or folders at launch for the import review (`-plRoute import`); with `-plImportSave` they are saved at once, so `-plRoute song-ccli-<number>` opens an imported chart.
- `-plImportLineup` (Debug builds only, with `-plImportSave`) makes the saved songs this Sunday's whole lineup, so a UI test can watch the phone time the next lineup ahead; `-plTimingReadout` (Debug builds only) adds the `chord-timing-readout` element, whose label lists what each song's timing came to and the chart each was made for (`settled:song=timed,other=not-timed:noMatch|charts:song=<hash>`); `-plTimingStore <file>` (Debug builds only) keeps the run's timings in that file, so a second launch meets them; `-plTimingServices offline|tempoFails` (Debug builds only) makes both timing services, or the tempo service alone, fail for the run.
- `-plScan <path>|<path>` (Debug builds only) stands in for the camera, which the simulator lacks: Add song > Import a chord sheet shows Scan with the camera, and tapping it takes those pictures, or each page of a PDF, as the pages of one scan.
- `-plDataRoot <id>` (Debug and Speed builds) gives the launch its own data root: its own UserDefaults suite and its own folder for the church store, chord timings and session token, read once by `DataRoot` (`Domain/DataRoot.swift`) and handed to the store and every settings reader in `App/AppDependencies.swift`, with ids of letters, digits and hyphens.
  A new id starts empty, the same id again keeps what the first launch saved, and opening a new id removes the earlier roots, so a test never starts with what another test or an earlier run chose; there is no list of keys to forget.
  Without it the app uses the standard defaults, and the launch reaches the real server address; with it, and no `-plServer`, the launch has a dead stand-in server (`http://127.0.0.1:9`).
  A launch argument such as `-myPart`, `-myPartPlays` or `-diagramInstrument` still picks one value for that launch.
  The system's own state, such as the app icon a test chose, is not in the root.
- `pl-idle` (Debug and Speed builds) is a 2-point accessibility element at the top left of the root view whose label says `idle root=<id> rounds=<n>` or `busy saves=<n> sync import root=<id> rounds=<n>` (no `root=` on a launch without `-plDataRoot`): the data root the app runs on, changes waiting to reach the server, a sync round or push running, a song file being read, and how many sync rounds have ended.
  `UITestCase.launch(_:)` takes a `LaunchScenario` (route, state, server, arguments, `freshRoot`) and is the only way a UI test starts the app; `app.waitUntilIdle()` and `app.waitForSyncRound()` read `pl-idle`, so a test never sleeps for a save or the 30-second sync loop (`ios/Tools/check_ui_waits.py` fails a fixed wait over 10 seconds).
  Every launch and relaunch also reads it for the test's own data root and fails at once when the app runs without it: something else opened the app, such as a Live Activity an earlier run left, so it has none of the test's launch settings.
  A launch with `-plDataRoot` uses stand-in Live Activities, which start, read and end none, and `task_simulator.sh run` and the full run remove the app before the first launch, which ends any that an earlier run left.
- A UI test waits for an element with `appears(within:)` (`PraiseLineupUITests/ElementWait.swift`), never `waitForExistence`, which `check_ui_waits.py` fails: XCTest's wait looks first a second after it is called, and `appears(within:)` looks at once and then every tenth of a second (issue #1293).
  It can return while the screen is still moving, so a test then waits for the next thing it checks: `waitForNonExistence(timeout:)` for an element that has to go, `XCTAssertFalse(element.appears(within: 1))` for one that must not come up.
- A UI test answers a question iOS itself asks, such as for notifications or the microphone, with `answersQuestion(within:)` on the question's button (`PraiseLineupUITests/ElementWait.swift`), never one `tap()`: iOS drops a touch that lands while the question comes up, so it taps until the question has gone.
- A UI test presses a key with `press(_:modifiers:until:reached:)` (`PraiseLineupUITests/KeyPresses.swift`), never `typeKey`, which `check_ui_waits.py` fails: it sends a harmless key first, since the simulator can lose the first one, and waits for the effect the test names.
  Start over and an erasing sign-out or delete forget the same, and every other choice the person made on this device (`Store.wipe` runs `DeviceErase`; `docs/TECH-SPEC.md` section 7).
- `-plSilentAudio` plays the click and the pad into memory at real speed instead of through the audio output, for UI tests and pictures (see the dark wake note below).
- `-plPayments` (Debug builds only) turns payment on for one run, so `PlusTests` and `PlusUITests` can exercise the purchase code (PLS-320, `Purchase/Payments.swift`); Release builds keep it off.
  Every shipped build is free for now: no 30-song limit, no Plus screens or App Store check at launch.
- `-plState loop=<section>,ladder=1` starts the song page looping that section (counted from 0) once the click plays, with the ladder on.
- The Display sheet's Song order switch is kept on the simulator between runs, so a test that needs it on passes `-songOrder YES`.
- `-plState practiceDays=<n>` marks the n days before today as practice days and `played=<song id>` that song as played today; `ownSetlist=1` (with `justMe=1,own=<n>`) puts the own songs in the Just me setlist (Today's practice, `Domain/TodaysPractice.swift`).
- `-plState progress=holy:by-heart+fount:learning` sets song progress marks (`learning`, `can-play`, `by-heart`; PLS-975, `Domain/SongProgress.swift`).
- `-plAnalyticsEcho <url>` (Debug builds only) sends the anonymous analytics signals to that address instead of TelemetryDeck, under a stand-in app id and even in a test launch, so `FirstRunUITests` can read the practice-started bodies the app sends (PLS-751 part 1, `Analytics/Analytics.swift`; TECH-SPEC section 14).
- `-plState key=value,...` sets a routed song's state: `key=A`, `capo=2`, `lyricsOnly=1`, `notes=0`, `fit=0`, `size=24`, `columns=2`, `practice=60`, `playing=1`, `autoScroll=1`, `ready=1`, `focus=1` (iPad), `page=1`, `smallest=20`, `part=drums`, `sheet=key|capo|display|order|chord:G` (`order` opens Song order), `sharedInk=1` (on a lineup song: the sample lineup's entry gets a lineup song id, so a leader can share a drawing, and a member finds Anna's drawing shared on it), `movedNote=1` (the first section's heading shows a note shared with the team and a private one whose line is gone), `mixedInk=1` (beside `sharedInk=1`: the leader's own chart shows a drawing shared with the team and a private one).
  For every route it also sets who this person is and how This Sunday stands: `me=leader|member|<name>` (Anna Visser leads, Daniel Bakker plays keys), `readySongs=holy+fount`, `offline=1`, `announce=0` (the announcement dismissed), `unscheduled=1`, `stageSong=4` (stage mode starts on that song; with `columns=` that song takes the column choice), `team=14` (the sample band made that many people, for a team of another size), `appleLink=well+grace` (those songs of This Sunday's setlist get the leader's Apple Music link), `events=member|leader|admin` (or `solo-` before it: a church on a server with no server behind it, Ruth Jansen in that role, with two church events; sync stays off) for church events and the Calendar link in Members, `artistSong=1` (adds a group song by Phil Wickham and Brian Johnson, so New releases has artists to ask about), `notSent=1` (after `groups=2` or `events=`: the server refused a new date of each group, `not-sent`, and a new song of the open one, `not-sent-song`).
  For Tools: `tuner=demo` shows the design's live reading (A, 12 cents flat, with a 4-second trail), `tuner=demo-held` the same string gone quiet (7 cents flat, dimmed under Last reading), `tuner=demo-intune` a finished string in tune again, `tuner=demo-strum` the strum check with a result (one string off, one not heard, the rest in tune), `tuner=demo-wait|demo-hold|demo-finish|demo-call|demo-call-auto|demo-all|demo-listen` one still page of a string's finish and the call to the next, and `tuner=demo-run|demo-one|demo-last|demo-slip` strings played by a script (all of them, only the first, only the last, and the first, out of tune once it is tapped), all without asking for the microphone; the reading of the first three is on the second string of the chosen tuning.
  For the song editor: `editor=sample` pastes PRD 7.5's Amazing Grace and fills the copyright line.
- The light theme is the `lightTheme` user default (`-lightTheme volt|evergreen|sunrise` for a run); Settings › Appearance lists the themes from `DesignTokens.lightThemes`, and dark mode ignores it.
  Each theme also names its app icon (`--theme-icon`): picking a theme sets that icon, and iOS shows its own alert when it changes.
- Display settings are plain user defaults, so `-smallestTextSize 14 -myPart Chords -appearance Light|Dark|Automatic -stageLook "Same as app"|Dark|Light` override them for a run.
- `-plTiming 1` makes stage mode report each song's opening time (from the tap or key that asked for it to its chart being fitted) as the position overline's accessibility value, for the stage UI tests.

Server answers: see the comment at the top of `ContractAnswersTests.swift`.
When the server changes an answer on purpose, record it in the backend (`RECORD_CONTRACT=1 swift test --filter SavedAnswersTests`), run `ios/Tools/sync_contract.sh` (it finds the backend next to this repository, or at `$PL_BACKEND`), and fix the app's types until the suite passes; `sync_contract.sh --check` exits 1 when the two copies differ.
The same script copies the server's saved push payloads (`PushPayloads/*.payload`, one per kind of push, with the mute it files it under).
Xcode copies every file in `PraiseLineupTests` flat into the test bundle, where this suite reads each `.json` file as a saved answer and `PushKindTests` each `.payload`, so another suite's JSON fixtures take their own extension, such as the `.metrickit` crash reports in `Fixtures/Diagnostics`.

Listen with Spotify (`PraiseLineup/Listen`): the suites are described in the comments at the top of their test files, starting with `ListenFixesTests.swift`.
Apple Music behind the same Listen: the suites are described in the comments at the top of their test files, starting with `AppleMusicPlaybackTests.swift`.
Sing-along versions: the suites are described in the comments at the top of their test files, starting with `SingAlongTests.swift`.
Setlist to an Apple Music playlist: the suites are described in the comments at the top of their test files, starting with `SetlistPlaylistTests.swift`.
New releases from the group's artists: the suites are described in the comments at the top of their test files, starting with `ArtistReleasesTests.swift`.
Real playback needs a device signed in to Apple Music with the MusicKit service ticked on the App ID.
Saving a real playlist also needs a subscription and Sync Library on.
Playing through the real Spotify app needs an iPhone with Spotify Premium; the app fetches the Spotify client id from Infisical and builds it in automatically.

Sign in with Google (`PraiseLineup/Account/GoogleSignIn.swift`): the suites are described in the comments at the top of their test files, starting with `GoogleSignInTests.swift`.
A real Google sign-in needs the app to be built from a clean copy of `main` with the install scripts, which fetch the iOS client id from Infisical automatically, and a server with the same id.

Run the UI tests on the simulator `task_simulator.sh` makes: the iPhone 18 Pro is the reference device.
While building, a change runs only the UI tests it adds or edits and its own screen's suite, on the iPhone 18 Pro and the iPad Pro 11, the latter with `sh ios/Tools/task_simulator.sh run --device "iPad Pro 11-inch (M5)" -- xcodebuild -project ios/PraiseLineup.xcodeproj -scheme PraiseLineup -destination 'platform=iOS Simulator,id={udid}' -only-testing:PraiseLineupUITests/<Suite> test`.
The rest of its list runs once on each device after the code review passes and before it merges.
The `ios-tests` skill has the rest of the rule: what runs again after a fix, which accessibility and server tests a change needs, and the repeats.
A change's UI and speed tests stop at 150 minutes in all, both devices, repeats and builds counted, and the rest waits for the full run: `ios/Tools/ui_minutes.py` plans each run from the seconds saved in `ios/Tools/ui_test_times.tsv` and keeps the working copy's tally, `task_simulator.sh run` refuses a run that would go over, and `ui_minutes.py report` prints the last line of the change's report.
A UI test that hangs is stopped after 10 minutes.
Each UI test has a row of saved seconds, and one over 60 seconds on a device a reason in it (`ios/Tools/check_ui_times.py`); `ui_minutes.py save` writes them from a run's log.
`test_ui_minutes.py`, `test_check_ui_times.py` and `test_nightly_ui_minutes.py` test all this.
The stage, This Sunday (its open song tint test runs only on an iPad), first-run, Settings rows and accessibility audit suites also run on the iPad Pro 11, as do `GigUITests` (its date page song tests run only on an iPad), `PadLibrarySearchUITests` and `RotatedPadUITests`, which run only on an iPad (there This Sunday, the Schedule and the lineup editor skip the audit's contrast check, since the song pane beside them shows the chart whose contrast the song page skips; the audit's hit-area check runs in a pass of its own, since together with the Dynamic Type check it named no element for the chart's lines and section names, which take a tap to add a line note, so the audit's rules for chart text could not apply to them; and at accessibility XL Settings and the core gallery page skip the Dynamic Type and text-clipped checks, which misread the sidebar's name card as it moves into the list).
Its New post tests also run on the iPad mini, where that sheet is at its shortest.
The song sheet's iPad caption test runs there too, for the same reason.
The iPhone Duo's simulator runtimes, iOS 27.1 and its own iOS 27.2, deliver no key press from the test harness to the app (a key typed into a text field lands nowhere while typed text does), so the stage pedal-key tests skip themselves there.
The stage page's width test can only fail on the iPhone Duo, whose cover display is the one screen with a strip down one side, so run the stage suite on it too when stage mode's layout changes.

Device Hub, Xcode's simulator viewer, keeps the Mac's clipboard and every booted simulator's pasteboard in step, in both directions, and a keyboard that rises soon after shows what arrived as a "Paste from" suggestion, where a test picture can catch it.
Anything written to a linked simulator's pasteboard (`simctl pbcopy` included) replaces the Mac's clipboard and reaches every other linked simulator within a second, so test against a closed one.
The scheme's test pre-action runs `ios/Tools/close_pasteboard_link.sh` for its destination, which stops the simulator's pasteboard daemon, across reboots and erases; `PasteboardLinkCheck`, the UI test bundle's principal class, then empties the pasteboard and fails every UI test on a simulator where the daemon has run since.
Runs using `task_simulator.sh` or the scheme handle this automatically; other runs need the script run by hand first.
Pasting from the Mac into a simulator that has run the tests needs the link opened again; the script says how.

Hot reload (`ios/Tools/hot_reload.sh`, AGENTS.md "Hot reload") is [stoke](https://github.com/rojcarranza/stoke), at the exact release `.stoke.json` pins by version and SHA-256; a task may start a session when it expects five or more looks at one screen, and then checks every look in it before running the UI tests.
The script downloads the release, refuses another checksum and runs it on the task's simulator; `hot_reload.sh totals` adds up the working copy's starts and reloads for the report line AGENTS.md asks of a task that ran a session.
stoke builds the app in its own folder (`.stoke/`) with Swift's replacement flags and `PL_HOT_RELOAD`, and inserts its loader at launch, so no target links anything and normal Debug and Release builds are unchanged.
The app's one part is `PraiseLineup/App/HotReloadRedraw.swift`, compiled only with `PL_HOT_RELOAD`: before new code loads it takes the root's content off the screen, and after it builds the content again, so the replaced bodies run.
With the content left on screen, as stoke 0.2.0's redraw-only hook did, an added or removed modifier ended the app on iOS 27.0.
`ios/Tools/test_hot_reload.py` tests the script.

## The Mac smoke check

PraiseLineup reaches an Apple silicon Mac as the unmodified iPad app ("Designed for iPad"), and no simulator shows what differs there: a panel does not get the presenter's objects unless `PLPresentationCarry` gives them, and reading one stops the app.
`python3 ios/Tools/mac_smoke.py` builds the app for the Mac, signs a copy and launches it once for each page in its `PAGES`, with `-plSmoke`.
`PraiseLineup/App/MacSmoke.swift`, in Debug builds only, then opens every panel the screens on show present with `plSheet` and `plFullScreenCover`, and the panels inside those.
The check fails on a fatal error, on a launch that does not finish, and on a `plSheet` or `plFullScreenCover` in the code that no launch opened.
So a new panel needs a page in `PAGES` that shows it; a panel bound to an item also needs `smokeItems`, the items to open it with; a panel no launch can open goes in `NOT_OPENED` with why.
`PraiseLineupTests/App/OpenWorkTableTests.swift` opens the panels the same way, to meet each page that holds unsaved work with every group and sign-in change, after which a sheet may say nothing new but why it cannot be saved; a new page needs a row in its table, or a reason it holds nothing.

The full run does it before an upload; run it by hand only when changing the check itself or chasing a failed Mac row of the full run.
It signs with this Mac's Apple Development certificate and a wildcard development profile that lists this Mac, so it reads the login keychain (an agent asks the owner first), and the app's windows show on the screen for some minutes.
`python3 ios/Tools/mac_smoke.py --set-up` makes that profile, once on each Mac and again when it expires, a year later.
It has Xcode sign an empty app for the Mac, which adds the Mac to the team's devices and makes the profile, and also makes a certificate on a Mac that has none; Xcode needs an Apple account of the team (Xcode > Settings > Apple Accounts).
On a Mac that can sign it changes nothing, and an agent asks the owner before running it.
The copy has its own bundle id (`com.rojcarranza.praiselineup.macsmoke`), no app group or push rights and a server address nothing answers, so an installed PraiseLineup and its data stay as they are; macOS keeps the copy's data folder in `~/Library/Containers`.
The copy lies in `~/Library/Caches/PraiseLineup` while the check runs, never in the temporary folder, from which macOS does not start an iPad app; it opens with the lid closed and the screen locked too.
The full run does it on a Mac that holds the file `mac-smoke-signing` in its nightly folder (`~/Library/Application Support/PraiseLineup/nightly`), and `nightly_ui_tests.sh --only mac` runs it there by hand.
A Mac that cannot run it ends with exit 3, and the run's summary shows its `not run:` reason, such as which part of signing is missing; the stage still fails the run.
It does not click, so it does not cover what only a tap does: an alert, a system sheet, a permission question or a gesture.

The rebuild loop, the time one look takes without stoke (edit, build, install and launch on the screen), is the figure a Hot session line compares with: 11 to 13 s with the simulator kept on, as `task_simulator.sh run` leaves it and AGENTS.md runs it, which is the figure the line uses; about 27 s when a look has to boot the simulator first (timed on 11 December 2026 on a 12-core Mac with Xcode 27.2 and an iPhone 18 Pro on iOS 27.0, Settings screen).
A stoke reload of a text edit took 1.6 to 1.9 s there, a cold start about 100 s and a warm start 15 to 32 s.
To time it again on another Mac or Xcode, build once (`xcodebuild ... -destination 'platform=iOS Simulator,id={udid}' build` inside `task_simulator.sh run`); then three times change a word in a screen's body and time one `task_simulator.sh run -- sh -c 'xcodebuild ... build && xcrun simctl install "$1" <app> && xcrun simctl launch "$1" com.rojcarranza.praiselineup -plRoute settings' sh '{udid}'` for the kept-on figure, or the same after `task_simulator.sh down` for the booting figure; for stoke, run a session and read `hot_reload.sh totals`.
Write the new figures here with their date and Mac.

`task_simulator.sh run` and `up` delete the simulators of closed tasks (a `PL-<8 hex digits>` simulator with no working copy in `~/Library/Application Support/infinitary/worktrees/<id>`, `.../work/worktrees/<id>` or `.../window-profile/worktrees/<id>`, that no build or test is using), and change nothing when none of those folders exists or the simulator list cannot be read in full; they read the task id from the working copy's folder name, else its `fm/task-<id>` branch.
`run` leaves its simulator booted, and the next `run` or `up` of any task, or the full run's speed stage before it measures, shuts down one that has waited 10 minutes.
They also delete one that no run or `up` has used for 24 hours, though its task is open, and a run that waits in the Mac's line for processors or memory shuts down every simulator that only waits (`ios/Tools/unused_simulators.sh`).
At most two of these simulators run at once on a Mac, those of other apps that use these scripts included (`docs/IOS-RUNS.md`): a third `run` or `up` shuts down the one that has waited longest, or waits in line until one is free (the `ios-tests` skill has the details).
A new simulator is a copy of `PL-base <runtime> <device>`, which the script makes once on a Mac (created, booted, left until its processes are quiet, shut down), since a copy first boots at the cost of a later boot and a newly created simulator at about twice it; delete the base with `xcrun simctl delete` to have it made again.
Before each boot the script stores the light look in a simulator that has none (`ios/Tools/store_look.sh`): a simulator that starts with no stored look writes a test's first switch to dark and keeps showing light until it starts again, so the light and dark UI tests fail on it.
The full run does the same for each of its clones.
A new simulator runs the lowest iOS runtime the Mac has, iOS 27.0 or later, that can make its device: iOS 27.0 where it is installed, else the next one up (iOS 27.2 on a Mac with only the 27.2 runtimes), and for an iPhone Duo one of its own runtimes, iOS 27.1 or its iOS 27.2, since iOS 27.0 cannot make one.
On a Mac with none they stop before making anything, and `PL_SIM_RUNTIME` names another runtime.

A simulator that has rebooted raises no keys for a field in use, as if a hardware keyboard were connected, and on its first boot the harness's typing can take the keys down and bring them back.
The scheme's test pre-action also runs `ios/Tools/keep_keys_on_screen.sh`, which keeps the keys up across reboots and marks the keyboard's slide-to-type tip as shown, so the tip never covers the keys in a test or a picture.
On such a simulator the keyboard's Hide key only minimizes the keys.
It also turned that setting back on, so later launches raised no keys until the harness pressed a key; since the app's debug build keeps automatic minimizing off (below), the setting stays off and later launches raise their keys.
So a test that hides the keys presses no key afterwards: the key press brings the keys back up and moves the page under the test's next tap, which on a busy Mac made the iPad song sheet test's tap on Save type into the note.
For per-task simulator management including this setup, see AGENTS.md, "Simulators per task", and the `ios-tests` skill; for other runs, the script needs to be run by hand, and `RotatedPadUITests`' Script note tests fail where no keys come up.

While the harness types, it attaches a hardware keyboard of its own.
As it attaches, iOS 27 turns automatic minimizing back on and takes the on-screen keys down until it detaches, whatever the script set, and now and then UIKit frees an animation of the keys before it reports stopping.
XCTest waits before and after every step until the app's animations are idle, at most 60 seconds ("App animations complete notification not received, will attempt to continue"), and its count of running animations, through its automation session or through accessibility, then never comes back to zero: every later step of that test waited 60 seconds twice, so the first-run rename test took about 19 minutes instead of 50 seconds on the iPad Pro 11, and the nightly UI stages of 23 November 2026 lost 16 minutes on the iPad and 5 on the iPhone.
So `keep_keys_on_screen.sh` also sets `plKeepKeysOnScreen` in the simulator's global settings, and the app's debug build on a simulator with that setting answers UIKit that automatic minimizing is off (`PraiseLineup/App/KeepKeysOnScreen.swift`, which replaces a private UIKit method and is left out of release builds): the keys stay up while the harness types.
`KeepKeysOnScreenTests` fails on a simulator whose UIKit no longer has that method.
The keys still go down when their field gives up its focus or its screen goes away, as when a song opens from the iPad Library's search or the song editor gives way to the song's page on Save, and now and then that left the same count stuck too (in 5 of 50 such openings on the iPad Pro 11; in two of the three nightly iPad runs of 10 December 2026, each of the three taps after Save that open the song editor again took about two minutes, and a test that had to act within a held save failed).
XCTest counts one up for each `animationDidStart:` UIKit's `UIViewAnimationState` hears and one down for each `animationDidStop:finished:`, never below zero, and UIKit freed the keys' animation state with a start whose stop never came.
So the app's debug build on a simulator, while XCTest runs in it, also counts each animation state's own starts and stops, and once no state still alive has an animation running it steps XCTest's count back to zero (`PraiseLineup/App/IdleAfterLastAnimation.swift`, which replaces two private UIKit methods, calls a private XCTest one and is left out of release builds); while an animation runs, XCTest waits for it as before.
`IdleAfterLastAnimationTests` reads XCTest's own count in the unit tests' host.
`PadLibrarySearchUITests` reads the tempo on the dock's Click, not the click bar's Stop click, which hides 3 seconds after the count-in.
A test that must act while a save is on its way still holds that save until released rather than for some seconds (`LineupServerGroupUITests`, below).

While the Mac is in a dark wake (its display off, awake only for background work, as during night runs), its audio output takes in nothing.
A simulator app that starts the audio output waits for its first audio cycle, and the simulator's audio client aborts the app 9 seconds later ("Cleanup: RPC timeout.
Apparently deadlocked.
Aborting now.").
So no test opens the audio output, except one: `MetronomeSoundTests.testLiveCountInReachesTheOutputInFull`, because the count 1 that never sounded showed only on a live engine (starting its nodes into memory is too fast for beat 0 to be late).
That test runs on the Mac with the Domain package, so `ios/Tools/package_tests.py` first plays a one-second silent clip with a 4-second limit (`Tools/audio_output_probe.py`, checked by `python3 ios/Tools/test_audio_output_probe.py`) and sets `PL_MAC_OUTPUT_STALLED` for the tests when it does not finish; the live test then skips and says why.
Its twin `testSilentCountInReachesTheOutputInFull` runs the same body on the in-memory engine every run.
Other unit tests render the metronome, the pad and the player offline, on an engine passed in with `managesSession: false`.
The tuner's unit tests feed it windows with no microphone; the tuner reads its engine's input node, which makes the audio unit, only when it opens the microphone, and closing takes the tap off the node it was put on (`Tuner.closeInput`), so leaving a tuner a test marked as listening makes none.
A UI test or picture harness that starts the click or the pad, or loads a recording, launches with `-plSilentAudio`, which plays them into memory at real speed (`Packages/PracticeAudio/Sources/PracticeAudio/AudioOutput.swift`), so the beat lights and the player's time still move.
Loading a recording alone needs it too: a live engine opens the output as soon as its mixer is read.

XCTest fails a UI test with "Critical process PraiseLineup crashed in …" when the Mac's crash reporter tells it that a process of the app's name crashed and the test is not tracking that process.
The crash reporter tells it of a crash on any simulator of the Mac, so the app aborting on another run's simulator (as in a dark wake above) failed UI tests on this one while their own app ran on.
Every UI test case derives from `UITestCase` (`PraiseLineupUITests/UITestCase.swift`), which records such a crash as a warning naming where it was, and the test goes on, when it was on another simulator.
It reads the app's crash reports in `~/Library/Logs/DiagnosticReports` written since the test started, whose `procPath` names the simulator (`…/CoreSimulator/Devices/<id>/…`): one from the test's own simulator keeps the failure, naming the report.
The Mac stops saving an app's crash reports once it holds its limit of them (its log then says "not saved because the limit of 25 logs has been reached"), so with no report it checks whether the app still runs on the test's own simulator: a simulator runs one copy of an app, so if it does, the crash was elsewhere.
A test that ended its own app with `app.terminate()` has no copy running, and XCTest often delivers the notice of a crash elsewhere while it ends the app, so with neither a report nor a copy `UITestCase` reads how the app ended on the test's own simulator, in that simulator's log: SpringBoard logs each end of an app with its exit status ("Process exited: … domain:signal(2) code:SIGABRT(6)" for an abort).
The test runner reads it with the simulator runtime's own `log show` (`usr/bin/log` in the runtime folder `DYLD_ROOT_PATH` names, started with the runner's environment less the variables that load XCTest into a program, since a simulator's program needs the rest), which takes a few seconds (it gives up after a minute); the Mac's `log` cannot read the Mac's log from there, since a simulator's processes reach the simulator's log service, not the Mac's.
When every end of the app there since the test started was one something asked for, as `app.terminate()` does, the crash was elsewhere and the failure becomes a warning; any other end, such as an abort (SIGABRT), no end, or a log it cannot read keeps the failure.
A crash of the app the test launched is reported as "com.rojcarranza.praiselineup crashed" and is never touched.
XCTest names testmanagerd, the simulator's test service, the same way ("Critical process testmanagerd crashed in (null)"), or says "Lost connection to testmanagerd" when it was its own.
A busy Mac's simulators crashed it many times a night, and 18 of the 23 reports the Mac held crashed in its `ScreenRecordingProvider.stopScreenRecording`, ending XCTest's video of a test, so the `PraiseLineup` scheme takes screenshots instead (`preferredScreenCaptureFormat = "screenshots"`, Test, Options, Screen capture format in Xcode).
That also takes away the 10 to 30 seconds each UI test spent after its last step while the video was written.
Its report names no simulator in `procPath`, since its program lies in the simulator runtime (`/Volumes/VOLUME/*/testmanagerd`), so `UITestCase` reads the simulator from the report's `coalitionName` (`com.apple.CoreSimulator.SimDevice.<id>`).
With no report it finds the test's own simulator's copy by its parent, that simulator's `launchd_sim`; the simulator starts the service again after a crash, so the copy shows the crash was elsewhere only when it has run since before the test started, and a copy started since keeps the failure.
`CrashReportsTests` checks all of that on three real reports, the app launched and ended by a test and read back from the simulator's log, real lines of the app aborting on a simulator, the test runner's own process and its simulator's testmanagerd, and the principal class fails a UI test case that derives from `XCTestCase` instead.
Before trusting any other crash failure, or a crash you found yourself, check that it names your run's simulator: `python3 ios/Tools/crash_reports.py [minutes] [process]` lists the app's crashes, or another process's such as testmanagerd's, of the last hour, or of those minutes, with the simulator each was on, from the saved reports and from the Mac's log, which names an app's crash with no report too.

A unit test that reads what a SwiftUI view draws takes its picture with `cpuPicture(of:scale:)` (`PraiseLineupTests/Support/CPUPicture.swift`), which draws on the CPU, never with `ImageRenderer.cgImage`, which draws on the GPU.
On the simulator the first GPU drawing of a run waits for a Metal pipeline the Mac builds (the log says "building pipeline path_exterior ... took"); on a loaded Mac that build took from 7 to 325 seconds, and `cgImage` gives up after 6 ("image provider ... timed out while waiting for phase 6", three times) and returns a clear picture.
`IconTests` and `ProgressRingTests` draw this way.
`ProgressRingTests` then reads the count with Vision, which still uses the GPU but waits for it instead of giving up: with the simulator's GPU host paused, the test took ten minutes and passed.

`PL_SHOTS_DIR=<folder>`, `PL_SHOTS_BASELINES=check` or `PL_SHOTS_BASELINES=record` trigger the four screenshot harnesses (`ChartStateScreenshots`, `SundayStageScreenshots`, `TeamToolsScreenshots`, `EditorScreenshots`).
In photography mode (`PL_SHOTS_DIR`, the old mode, where `testLightDefault` takes each state once and the other three tests skip), `xcodebuild test ... -only-testing:PraiseLineupUITests/ChartStateScreenshots` photographs every chart state once into that folder on the chosen simulator; similarly for `SundayStageScreenshots` (This Sunday, Schedule and stage mode), `TeamToolsScreenshots` (Team, Tools, Settings, Welcome and Join) and `EditorScreenshots` (song editor, lineup editor and its sheets).
In check mode (`PL_SHOTS_BASELINES=check`), each harness has one test for each of four looks (light and dark, default and largest text size), such as `testDarkLargest`; each photographs every steady state in its look and compares each with the approved picture in `ios/ShotBaselines/<device>/` (e.g. `iphone-1206x2622` for iPhone 18 Pro); a difference fails the test and attaches the new picture and a difference picture.
In record mode (`PL_SHOTS_BASELINES=record`), the harnesses write new approved pictures: run it only for a change meant to move the layout, then commit the new pictures.
`ChartStateScreenshots` makes a launch that comes up on Welcome once more, keeping its screen and arguments with the result, and fails that picture if it comes up on Welcome again (`ShotLaunchTests`).
Both modes need a simulator on the iOS version `ios/ShotBaselines/ios-version` names, and fail at once on another: iOS versions draw a symbol or place a line a fraction of a point apart.
A change to how a chart is drawn or fitted runs the check before it merges (the `ios-tests` skill, "The approved pictures").
The full run's iPhone UI stage runs on that version and sets `PL_SHOTS_BASELINES=check` for its pass, so a picture that no longer matches fails that stage's row and gets a fix task like any failed test; the iPad stage does not, because only the iPhone has approved pictures.
Use `sh ios/Tools/compare_screenshots.sh check|record <udid>|--two [harnesses...]` as a convenience wrapper that sets these environment variables and xcodebuild's `-only-testing` flags; `PL_SHOTS_ONLY=name,name` and `PL_SHOTS_DIR=<folder>` narrow it further (the folder keeps failed pictures).
With the id of a stock simulator (`task_simulator.sh run --stock`) it takes the four looks one after the other on that one, and it refuses a slim one; with `--two` it builds once and takes the light looks and the dark looks at the same time on the task's two stock simulators, or one after the other while another task waits for one (`python3 ios/Tools/test_compare_screenshots.py` tests this).
`-only-testing:PraiseLineupUITests/GigUITests` plans a gig, builds its setlist and stages it across two sets on `-plState band=1`, photographing each screen into the `PL_SHOTS_DIR` folder.
States that move on their own (playing, count-in, the Files picker, imports from files) and dark states (whose light twin covers them) are not checked or recorded.
Pictures are reduced to a quarter screen in grey with the status bar masked, so layout changes show as test failures while clock changes and anti-aliasing do not.
A picture with the on-screen keys up (the Join page) is masked from the keys' top edge down too: the system draws them, and a simulator's keyboards decide whether they show a globe key and a language label.
The page above the keys, and where the keys start, are still compared.
`ShotComparisonTests` checks the comparison logic itself without the app.
`PL_IMPORT_FILES=<path>|<path>` feeds the import states (the review and imported charts); without it they are skipped.

`PraiseLineupUITests/AppStoreScreenshots` photographs the App Store listing's eight screens (a chart with a chord's diagram, stage mode, This Sunday, the Key sheet, the Schedule, the team's feed, the tuner and the Library) in English or Dutch, at the default text size in light mode, into the folder `PL_STORE_SHOTS_DIR` names (`PL_STORE_LANGUAGE=en|nl`); without the folder it skips, and it never compares with approved pictures.
`sh ios/Tools/app_store_screenshots.sh [folder]` runs it in both languages on the task's own iPhone 18 Pro, iPhone 18 Pro Max and iPad Pro 13-inch (M5) simulators with a 9:41 status bar, and checks each picture has the size App Store Connect takes; `docs/app-store/screenshots.md` says which sizes and how to upload them.

`PraiseLineupUITests/LineupServerGroupUITests` runs on request against a local server (`ios/Tools/with_local_server.sh` starts the backend's server on a throwaway database): a leader creates a church, adds starter hymns in the lineup editor and edits, reorders, publishes, reopens and relaunches, checking each sync against the server's own answer.
The test's own requests are in `LineupServer`: a sign-in or read of its own that fails ends the test at once, naming the request with its status or error, and a wait that runs out names the church songs, setlists and lineup the server held.
`LineupServerTests` checks this with made faults and needs no server.
Two more tests cover a slow connection: the song's sheet open when the sync renames the hymn, and a hymn added while the lineup is being saved.
Two more hold a song's first save past the app's 20-second timeout: the repeat leaves one church song, and an edit made after the phone gave up reaches that song.
Two more do the same to a new Sunday's first save: the repeat leaves one Sunday that publishing reaches, and a script note typed after the phone gave up reaches that Sunday.
Three more cover a screen open when a first save's answer renames the song: a typed song's chart, which also runs on the iPad in landscape, the song editor, and a starter hymn's chart opened from This Sunday.
One more holds the sync a pull to refresh runs for 4 seconds, past the pull's bounce: the Library comes back to its top when the refresh ends, with no empty band over its title (PLS-862).
Two more edit a published setlist and tap Publish changes, one opening the editor from This Sunday and one from the date's page a tapped push opens: the editor closes, the page it was opened from shows the edited setlist, and the server has it published (issue #1195).
One more takes every song out of a published setlist: the editor and This Sunday say the team still sees the earlier setlist, and Publish changes leaves the server with an empty one, published (`LineupServerGroupUITests+EmptiedSetlist.swift`).
Start `python3 ios/Tools/slow_proxy.py <proxy port> <server port> <rules file>` and pass `PL_LINEUP_SERVER=http://127.0.0.1:<proxy port>/` and `PL_SLOW_RULES=<rules file>`; without the server every test skips, and with a server but no rules file the nine slow ones fail.
`with_local_server.sh` starts the proxy and passes both, so a run through it needs neither step.
Each test writes the hold it needs into the rules file and deletes its test account.
A rule holds a request for some seconds (`METHOD regex seconds`) or until the test takes the rule away (`METHOD regex until-released`); meanwhile the proxy answers the phone `102 Processing` every 5 seconds, so the app's 20-second timeout, which counts only time with nothing received, never ends the request, and the phone then gets the server's own answer.
The proxy adds each request it holds, as its method and path, to the rules file's name with `.held` after it as the hold starts.
The four tests that act while a save is on its way (the sheet, the hymn added while the lineup is being saved, the song editor and the chart opened from This Sunday) wait there until the save has left the phone, hold it until released, and let it go only once the screen is open or the hymn counted: a hold of some seconds under the timeout lost to the stuck animation count above, as each tap then waited 60 seconds, and in the nightly run of 10 December 2026 the song editor opened five minutes after Save, long after its 17-second hold had ended.

`PraiseLineupUITests/TwoDeviceJourney` runs the app on two simulators against a local server (`PL_JOURNEY_SERVER`), one phase per `xcodebuild test-without-building` run: A (the leader's simulator) creates a church, publishes a two-song lineup and turns notifications on; B (the member's) joins by the invite link, marks the lineup ready, posts and turns notifications on; D (the member's, started first and waiting) and C (the leader's) show the ready mark, the post, an announcement and its push banner arriving on the member's open app; E deletes the two accounts.
Pass `PL_JOURNEY_SERVER=<url>` (the phases share one server, so start `ios/Tools/with_local_server.sh` once around all five), `PL_JOURNEY_PHASE=<A..E>`, `PL_JOURNEY_DIR=<folder the phases share>`, `PL_JOURNEY_RUN=<tag for this run's accounts>` and `PL_SHOTS_DIR` for the pictures; without the phase every phase is skipped.
The local server has no APNs key and sends no push, so C saves the push the server would send the member for its announcement (`announcement-push.json` in the shared folder, with the run's team and post ids): once C has passed, deliver it to the member's simulator with `xcrun simctl push <member udid> com.rojcarranza.praiselineup <folder>/announcement-push.json`, and the open app shows the banner and fetches the feed D waits for.
The full run does this itself.
Apple's own delivery is `PushDeliveryUITests`, run on request.
On a simulator just booted from a clone the system can take minutes to ask about notifications (SpringBoard starts its notification service late, later still when the Mac is busy), so A and B wait up to ten minutes for the question.
Each phase is its own test run, so phases A and B write the data root their first launch made to the journey folder and C and D open it again: the session and the store A and B saved stay in that root, never the Keychain, and a new run starts on an empty root, so no keychain reset is needed.
`PraiseLineupUITests/ShareFromSafariUITests` (PLS-649) shares a saved chord page from Safari to PraiseLineup on the simulator, taps Save in the panel and finds the song in the Library.
It needs the page served: run it inside `sh ios/Tools/with_share_page.sh <command>`, which serves `PraiseLineupTests/Fixtures` on a free port of 127.0.0.1 and sets `TEST_RUNNER_PL_SHARE_PAGE_URL`; without it the test skips, which is not a pass. `EditorUITests/testReadThisPageFillsTheTitleAndTheChart`, `EditorUITests/testAPageThatStatesNoKeyFillsTheKeyOfItsFirstChord` and `FirstSongsUITests/testPasteInTheAddSongSheetBringsAWebAddressThatOffersReadThisPage` (the song editor's Read this page) need the same page and skip without it.
It opens the page as a link does and types nothing into Safari: until November 2026 it typed the address, the keys' animation above then made each later step wait 60 seconds on an iPhone, and the test took 11 minutes there instead of under one.
On an iPad it finds Library in the sidebar and Share in Safari's bar, where an iPhone has a tab bar and Safari's page menu; until November 2026 it looked for the tab bar alone and failed on the iPad Pro 11-inch.
On an iPhone it taps the page menu only once the button reads `Page Menu`: after a page Reader can show loads, Safari can write "Reader Available" in its address bar for about two seconds, and a tap on the button meanwhile (`Page Menu, Reader Available`) turns Reader on instead of opening the menu.
The test failed that way in two of six nightly runs at the end of November 2026, each on a new simulator.


`PraiseLineupTests/Listen/RecordingTempoTests` (PLS-767 part 1) has one live test, `testTheLiveServiceGivesPraiseYouAnywhereItsTempoAndTheSecondLookupAsksNothing`, which reaches the real api.reccobeats.com with a public song title (no key, no account) and skips without `TEST_RUNNER_PL_LIVE_RECCOBEATS=1`.
Its other tests use saved answers and run with every unit run.
`PraiseLineupUITests/ChordTimingUITests` (PLS-706, PLS-767 part 3) opens an imported chart with a recording picked, and checks that the phone times it by itself (the readout says it is timed, with the demo player playing and no beats typed) and that the light does not follow the recording and that Edit chart has no Time chords button.
Its journeys reach the real lrclib.net and, except where noted below, reccobeats.com, so they run on request with `TEST_RUNNER_PL_LIVE_LRCLIB=1` (nothing else is set: each chart's Spotify pick is a launch argument and each launch starts from an empty store and an empty timing file, except the one journey below that names a timing file); `PL_SHOTS_DIR` photographs each step.
The fit's play-order rules (PLS-706 part 3, PLS-775, PLS-776, PLS-777, PLS-779) are unit tests (`ChordFitTests`, `ChordTimingTests`).
`testEditChartHasNoTimeChordsButton` needs no network and runs with every UI run.
`ChordTimingUITests/testTheNextLineupsSongIsTimedWithoutBeingOpened` (PLS-767 part 3) launches with an imported chart as this Sunday's lineup (`-plImportLineup`), a recording picked for it and `-plTimingReadout` (a debug-build element, `chord-timing-readout`, that lists what each song's timing came to), never opens the song (it starts on the Library, where neither an iPhone nor an iPad shows a song page: an iPad's This Sunday opens the lineup's first song beside the list, and that page asks for its own timing), and waits for the readout to say `<song>=timed`: the app times the next lineup's song ahead of time (a not-timed answer such as `<song>=not-timed:noMatch` fails it).
Beside it, `testASongTimedEarlierIsTimedFromThePhonesStoreWithNoNetwork` launches twice on the Library, on one `-plTimingStore` file, the second with `-plTimingServices offline`; `testAChartChangedAndSavedIsTimedAgain` removes a chord in Edit chart, saves, and waits for the readout's chart to change with the song timed again; `testAFailingTempoServiceStillTimesTheChartAndChangesNothing` launches with `-plTimingServices tempoFails`.
The lineup, edited-chart and store journeys' first launches reach the real lrclib.net and reccobeats.com; the tempo-failure journey reaches lrclib.net only; the offline journey's second launch reaches neither.
All run with the other live journeys, on `TEST_RUNNER_PL_LIVE_LRCLIB=1`.


`PraiseLineupTests/Domain/SongOrderTests` and `PraiseLineupUITests/SongOrderUITests` (PLS-750) cover the song order guide.
`PraiseLineupTests/Screens/PracticeLoopTests` and `PraiseLineupUITests/PracticeLoopUITests` (PLS-751) cover looping a section and the tempo ladder, the ladder's climb test waits one pass of Amazing Grace's Verse 2 at 58 BPM, about 40 seconds, and the two offer tests wait past the click's bar's 3 seconds to see that Loop has not moved (issue #1038).
The unit tests check the written order (a repeat as many times as its count says), a team's order shown only while it fits the chart, the strip joining a section played again in a row, the sheet's moves, adds and removes, the save into the chart's play order (kept as a version, refused when it leaves a section out), the Display switch and the feature switch.
The UI tests import a hymn as the person's own song, drag its Bridge before the last Chorus, add a Chorus and go back to the written order, saving each time; check that a Songbook song's order is read only; turn the Display switch off and find no order on the song page or in stage mode; check that stage mode shows the order under the song's title; and run Apple's accessibility audit on the song page with its order and on Song order.
They write pictures of each state when the runner has `TEST_RUNNER_PL_SHOTS_DIR` set.

`PraiseLineupTests/Domain/SongProgressTests` and `PraiseLineupUITests/SongProgressUITests` (PLS-975) cover song progress marks.
The unit tests check that a mark is kept per song, that marking ready offers Can play only below it and never lowers a mark, that closing the offer keeps the mark, that the ladder offers at the song's tempo only, and that the mark travels with the song preferences ("" clears it, a missing field keeps it).
The UI tests find the marks on This Sunday's and the Library's rows, set and clear a mark on the song page with the practice tempo shown against the song's, take the Can play offer after Mark ready, and find nothing with the switch off.
They write pictures of each state when the runner has `TEST_RUNNER_PL_SHOTS_DIR` set.
`PraiseLineupTests/Domain/TodaysPracticeTests` and `PraiseLineupUITests/TodaysPracticeUITests` cover Today's practice (the practice log, today's songs, the weekly goal and the daily reminder); with `PL_SHOTS_DIR` set the UI suite photographs the card on This Sunday, Next gig, Home with two groups and Practice and the reminder in Settings > Notifications.

`ios/Tools/nightly_ui_tests.sh` is the full run (PLS-125, item 1), started by hand before a TestFlight upload, on the Mac the release is cut from; nothing schedules it.
The script, its folder, its variables and its "Nightly passed" words keep the name they had when it ran every night.
It tests `origin/main` of the app and of the backend in checkouts of its own (`--here` tests this working copy and the backend clone as it is; `with_local_server.sh` stops a run whose backend clone is on a branch behind its `origin/main` unless `PL_ALLOW_STALE_BACKEND=1` is set (`test_with_local_server.py` checks it), `--ref` another app ref, `--only phones|ipad|live|journey|tsan|speed|archive|mac|orders` part of the run), builds once while it starts its local server, then runs: `SyncLiveTests` on an iPhone clone;
  - the five `TwoDeviceJourney` phases from one script on two iPhone clones (A and B, then D started and waiting, then C, then the push C saved delivered to the member's clone with `xcrun simctl push`, then E, which deletes the test accounts even when an earlier phase failed);
  - the speed stage (below);
  - the release archive (PLS-813, part 3: `check_archive.py build` writes the Google, Spotify and TelemetryDeck ids from Infisical into the checkout with `release.write_ids`, makes an unsigned Release archive of it with `CODE_SIGNING_ALLOWED=NO`, so it needs no certificate, and checks it: the three ids in the app's Info.plist are not empty, the binary holds the live server address and the Release entitlements open invite links for it, the app holds a readable `PrivacyInfo.xcprivacy`, the app holds `ChordDiagrams_ChordDiagrams.bundle` with `ChordShapes.json`, `UkuleleShapes.json` and the licence and `Domain_StarterSongs.bundle` with `StarterLibrary.json`, the Widget, Notifications and Share extensions are embedded, `Payments.releaseEnabled` is `false` in the source that was built, and neither the binary nor its dSYM holds the name of a test seed or stand-in (`seedTwoGroups`, `FakeStorefront` and the others that compile only in Debug and the Speed build); any failed check is a failed row, `Release archive, unsigned`, with each problem in its words, and so a fix task like any other failed stage; the run reads Infisical with the nightly's own login, `infisical-identity` in the nightly folder, or else its Mac's own `infisical login` (`docs/SECRETS.md`), and the stage's archive and derived data are deleted when it ends; `python3 ios/Tools/test_check_archive.py` and `test_nightly_archive.py` check it);
  - on a Mac whose nightly folder holds `mac-smoke-signing`, the Mac smoke check ("The Mac smoke check" above);
  - random orders of two people's changes, from a new seed that `orders.log` names (`proofs/cases/app/random-orders.sh new <count>`; the same seed and count play the same orders again), then 1,000 more whose every request is also asked of a real server of the row's own, which has to answer as their pretend server did (`proofs/cases/app/same-answers.sh`; `same-answers.log` names the server's version and each difference);
  - the app's unit tests under the Thread Sanitizer (`tsan_unit_tests.sh`), then the one chart test that takes a sample of the songs there, again on every song as an ordinary test (the row `Chart fit on every song, no sanitizer`, from the run's own build; it passes only when that one test passed and was not skipped);
  - the server's tests under it (the backend's `scripts/test-tsan.sh`, built in a folder that outlives the run's backend checkout, `PL_TEST_SCRATCH`, default `~/Library/Caches/PraiseLineup/server-tests`, so a fresh checkout fetches no package from GitHub while `Package.resolved` is unchanged; `test_nightly_servers.py` checks it);
  - and last, one after the other (PLS-1154), every UI suite on a clone of an iPhone 18 Pro base on the iOS version `ios/ShotBaselines/ios-version` names, since this stage compares the approved pictures (`ios/Tools/pictures_runtime.sh`, issue #1446), and then every UI suite on a clone of an iPad Pro 11-inch base, both bases made the first time, the iPad's from its own copy of the build's derived data; its clone is booted and settled only when the iPhone's stage has ended.
  `PL_NIGHTLY_UI_LANES=together` runs them side by side again.
Each simulator the full run makes has the app removed before its first launch, and the journey's two before each phase that launches it, which ends a Live Activity left behind.
The UI suites, the live sync tests and the journey run against a server of the run's own, started through `with_local_server.sh` and stopped at the end, never the shared test server; `FirstRunUITests`, `LineupServerGroupUITests`, `OwnerAdminUITests` and `LicensedCatalogUITests` among the UI suites take its address.
When both UI stages run, the iPad's has a second server of its own, started the same way once the first has built the backend, because one server has one owner account, licensed catalog, announcement list and set of switches: on 4 and 5 December 2026 the iPad's `OwnerAdminUITests` deleted the owner's account while the iPhone's `LicensedCatalogUITests` was signed in to it, so both catalog tests failed (when that server does not start, a failed row says so and the iPad's server suites skip).
Beside each stage's server the run starts what 12 more UI tests need and skipped before (PLS-835): `slow_proxy.py` in front of it for each UI stage, with an empty rules file of its own in the run's folder, so a hold one stage's test sets never delays the other's requests (`TEST_RUNNER_PL_LINEUP_SERVER` is the stage's proxy and `TEST_RUNNER_PL_SLOW_RULES` its file, which the 9 slow-connection tests of `LineupServerGroupUITests` write their holds to; with no rule the proxy forwards every request unchanged, so that suite's other tests run through it too); an owner id (`TEST_RUNNER_PL_OWNER_ID`, which `with_local_server.sh` passes to the server as `OWNER_APPLE_USER_ID=test:<id>`) for the 2 `OwnerAdminUITests` and the `LicensedCatalogUITests`, which need an owner; and a web server of the saved chord page (`TEST_RUNNER_PL_SHARE_PAGE_URL`, as `with_share_page.sh` serves it) for `ShareFromSafariUITests`.
The run's folder keeps each proxy's log (`slow-proxy-<stage>.log`) and each server's own log (`server-requests.log`, `ipad-server-requests.log`) until the run's folder is trimmed; `with_local_server.sh` writes its server's log to the file `PL_SERVER_LOG` names, and without it keeps the log only when its command fails.
A stage's proxy stops when the stage ends, and the page's server stops with the local server.
The other 17 never-run tests need things a Mac cannot supply by itself (lrclib.net, Apple's push key, the microphone, a Spotify sign-in, the owner's chord sheet folder).
`test_nightly_stop.py` checks the settings reach the UI stages, and `test_nightly_servers.py` that each stage reaches only its own server.
Nothing is retried but the app's Thread Sanitizer stage after a crash of the sanitizer itself (above), which the summary then says, a skipped test is counted and never a pass, a stage that runs xcodebuild fails when a test process died, even where xcodebuild failed no test and exited 0 because its own restart passed (`python3 ios/Tools/test_nightly_uncounted_crash.py`), a phase passes only when its one test passed, and a reported race fails a Thread Sanitizer stage: a log line with `ThreadSanitizer:` in it, as the sanitizer's warnings and summary read, never the bare word in xcodebuild's own command line (`python3 ios/Tools/test_nightly_summary.py` checks both).
The app's Thread Sanitizer stage keeps its result bundle in the run's folder and takes its passed, failed and skipped counts from it, as the other xcodebuild stages do: a race report can end the test process, xcodebuild then starts a new one, and the log's own totals cover only the last, so on 20 November 2026 the log read 0 failed where the bundle counted the two tests whose process a race report ended.
A stage other than the UI stages stops after `PL_NIGHTLY_STAGE_LIMIT` seconds (9000) and the whole run after `PL_NIGHTLY_TOTAL_LIMIT` (9 hours since PLS-1154: the UI stages took 2 hours 53 minutes to 3 hours 28 minutes each in December 2026 after 1 hour 24 minutes to 1 hour 38 minutes of other stages, so one after the other the whole run takes about 7.5 to 8 hours, less about an hour since the UI tests look for an element at once (measured on 26 December 2026 on the tests that passed before and after, issue #1293; `docs/RELEASING.md`), so start it that long before the upload is wanted; later stage times can trim the limit).
Both were 90 minutes and 4 hours until November 2026: the iPhone's UI suites then took 88 minutes without the local server's suites, which add about 9, both UI stages were stopped at 90 minutes on nights the server ran, and a night that cut them short still took 3 hours 26 minutes.
A stage also stops early enough to leave `PL_NIGHTLY_END_RESERVE` seconds (600) before the total limit for the summary and the cleanup, so a slow night still ends by itself with a row for every stage.
The log of a stage a limit stopped ends with the line that says which limit stopped it and after how long, after what the stopped xcodebuild wrote last; until November 2026 xcodebuild's `** BUILD INTERRUPTED **` overwrote that line.
Until November 2026 the stages ran one after the other with the two UI stages first, 70 to 90 minutes each on an ordinary night; on 19 November 2026, with the Mac at a load average of 500 to 900, both UI stages used up their 9000 seconds, the total limit stopped the live sync tests, and the journey and both Thread Sanitizer stages never ran (issue #596).
So the short stages go first and the UI stages last, the iPhone's and then the iPad's, and a slow night cuts only the UI stages short.
On 20 November 2026, the first night in that order, every other stage gave its result, but the stage limit stopped both UI stages, the iPhone's after 184 and the iPad's after 171 of 227 tests, and the run ended after 3 hours 17 minutes.
Nothing but the iPad's stage waits for the iPhone's, so the UI stages have no stage limit of their own and stop only at the reserve before the total limit; an iPhone stage that uses the time up leaves the iPad's none, and its row then says no time was left.
A full run that finished and failed only in tests can be rerun with a fix from `main`, on the same app code: `sh ios/Tools/nightly_ui_tests.sh --rerun <failed commit> --fix <fix commit>` runs only the failed and changed tests, and when all pass the failed commit is passed by both runs (`docs/RELEASING.md`, "Rerun what failed", has what it refuses).
A finished full run leaves `complete`, `exits.tsv` and `backend` in its folder for this; `python3 ios/Tools/test_nightly_rerun.py` checks what a rerun may be and when it passes, and `python3 ios/Tools/test_nightly_rerun_run.py` the script with stand-ins.
A stopped run still leaves its result: a signal records the stage (for a UI stage, the pass) it cut short as failed and stops its build, and a run with no finished stage reads as failed.
The run's cleanup always deletes its clones, checkouts and lock: stopping the time limits there never fires them, and a signal while it runs does not cut it short.
A stop in the middle of a stage, such as the total limit's or a Ctrl-C, also ends that stage's own time limit and phase D's run in the background before the script exits, so nothing of the run writes into a log or signals a process afterwards.
`python3 ios/Tools/test_nightly_stop.py` tests the script with stand-ins and no simulator: with the UI stages side by side (`PL_NIGHTLY_UI_LANES=together`), that the short stages run before the UI stages, that a stage stops in time for the run to end inside its total limit, that the UI stages run past the stage limit, that a stop while the UI stages run records both and ends them, that a stop in their local server pass records that pass as failed, and that the app's Thread Sanitizer stage reads its counts from its own result bundle; `python3 ios/Tools/test_nightly_ui_lanes.py` tests the same for the default order, the iPad's stage after the iPhone's; `python3 ios/Tools/test_nightly_pictures_ios.py` tests the iOS version the iPhone's stage runs on and what a Mac without it is told.
The result is `summary.md` in the run's folder under `~/Library/Application Support/PraiseLineup/nightly/runs` (`latest` points at the newest full run of `origin/main`, with the logs and `.xcresult` bundles; a `--here`, `--ref` or `--only` trial leaves it where it was), a `result` file in the same folder for a full run of `origin/main` or a `--ref` (`passed <commit>` or `failed <commit>`, and for a passing rerun `passed <commit> rerun <full run> <rerun>`, which `release.py upload` reads; `docs/RELEASING.md`), a macOS notification, and a comment on the GitHub issue `PL_NIGHTLY_ISSUE` names (a run that writes a `result`, and any rerun, passed or failed, in a clone whose `origin` is on GitHub, uses issue 690, "Nightly full run results"; `PL_NIGHTLY_ISSUE` names another, and empty posts no comment; the fleet picks each failure up from there).
The summary also says when a device's UI tests took over 10 percent longer in all than the saved full run, the `full run` row of `ios/Tools/ui_test_times.tsv`: find the tests that grew, and once the longer time is meant, save it with `python3 ios/Tools/ui_minutes.py save iphone <run>/ui-iphone*.log --total`, and the same for `ipad`.
A run with several simulators for each device (`PL_NIGHTLY_UI_WORKERS`) is not compared, as its log has no such lines.
The comment goes through `gh-axi`, never plain `gh` (`gh-axi` runs `gh` underneath, and prints its errors as `error:` and `code:` lines on stdout, which the script reads), so both must be on the PATH of the shell that starts the run.
A comment that fails says why, in gh-axi's words or that `gh-axi` is not on PATH: in the run log, in a notification, and in `not-posted` in the run's folder (`python3 ios/Tools/test_nightly_post.py` checks this and that plain `gh` is never run; `python3 ios/Tools/test_close_batched_workflow.py` checks the GitHub workflow's script).
So a failure gets a fix task within the hour (PLS-813, part 1; the first failed run, on 24 November 2026, waited 66 hours for one), the run also writes `failures.tsv` in its folder (tab-separated: stage, test id, message; the id is Xcode's `Suite/testName()`, and a failed stage that named no test, such as the build, a time limit, a race report or the speed check, has `-` for the id), the comment lists the failing test ids and the commits since the last passed run on this Mac (`git log` of `<last passed>..<tested commit>`, up to 20 subjects, only when that run is an ancestor), and a full run of `origin/main` or a `--ref` puts the commit status `nightly/full-run` (`success` or `failure`, "N of M stages failed") on the tested commit through `gh-axi api`, with the issue as its link; a status that fails says why in the same places as a comment that fails and a failed full run also puts a note with the commit and the failing ids in Infinitary's inbox (`infinitary-axi note`, source `praiselineup-nightly`, request id `nightly-failed-<commit>`; the inbox takes each only as one word of letters, digits and `. _ : @ / + -`, and until issue #1090 it refused every note, whose source was `praiselineup nightly`), the one trigger the app hears (it hears of no new issue comment) (`python3 ios/Tools/test_nightly_failures.py` checks all of this but the post to the inbox, which `test_nightly_post.py` checks against the inbox's rule).
The speed stage (PLS-125, item 13) runs `PerformanceUITests` on an iPhone clone: launch time, peak memory while stage mode pages through the sample songs, and the time from the tap on Start stage mode to the first song, five runs each.
Each memory run launches the app afresh: a peak counts everything the app holds, and until November 2026 the five runs shared one launch, so a block of memory kept from an early run on raised every later peak and the median with them (on 20 November 2026 one run kept 10 MB and the stage failed at +17% with no change to the app); now the median of five ignores one such run.
`ios/Tools/speed_baseline.py` fails the stage when a median is slower than `ios/Tools/speed_baseline.json` allows (launch +25%, memory +15%, stage opening +30%; faster never fails).
It also runs `testTabSwitches` (PLS-567) in a Speed build of its own (`-configuration Speed` of the scheme `PraiseLineupSpeed`, which holds the UI tests alone, as the unit tests cannot build against an optimised app; its own derived data): on `-plState groups=2,large=400`, a church of 559 Library rows, 78 Sundays and 40 band dates, it taps Library, Tools and Home five rounds and reads the intervals the app marks from the change of tab to the frame that draws the tab's content (`TabSwitchTiming`, subsystem `com.rojcarranza.praiselineup.speed`) with `XCTOSSignpostMetric`; each of the three switches is held to +100% of its baseline and to 0.25 s whatever the baseline says.
A switch ends when the destination tab's content has appeared and drawn (`TabSwitchTiming.arrived`): until PLS-743 it ended on the first frame after the tap, which comes before the tab's content is built, so Library at 2,000 songs read 0.15 ms where the wait was 242 ms.
`testLibraryAt2000Songs` and `testLibraryAt5000Songs` (PLS-743) launch the same church at 2,000 and at 5,000 songs five times each, open Library and type one letter, and read the first open (`ToLibrary`) and the search (`LibraryTiming`, from the text being set to the second frame after it); the first open is held to 0.5 s and a letter to 0.15 s.
`testAddFromLibrary` and `testBuildASetlist` (PLS-1116) launch with `-showStarterSongs 1` (the Songbook's 1,182 songs) five times each in the same Speed build: the first measures the setlist editor's Add from library opening (`SheetTiming`, from the tap to the second frame after the sheet's list appears) and one typed letter (`timedSearch("AddSearch")`), the second Just me's Build a setlist opening; the sheets are held to the same 0.5 s open and 0.15 s a letter.
Both took seconds while the sheets built a row for every song, and `PLListGroup` now stops a Debug build with a message naming the list above 100 rows, so a long list must be a `PLList`.
`testSongEditorChartTyping` and `testSongEditorTitleTyping` (issue #1209) open the song editor on Soldiers of Christ, Arise (175 lines, among the Songbook's longest charts), which `-plState groups=2,large=200` holds as a church song, in the same Speed build, one launch each, as the title is far below the chart: after a first letter, which also turns on Save and is not measured, each of five rounds types one letter into the chart or the title.
The app marks each key (`EditorTiming`, from the text being set to the second frame after it, `EditorChartKey` and `EditorFieldKey`), and each is held to 0.1 s a key (PLS-1183): while every key rebuilt the whole editor a key read 0.26 s in the chart and 0.22 s in the title, and 0.085 s and 0.056 s once only what the key changed was drawn again.
The title journey gets to the title by tapping it, as XCTest scrolls the page to an element before it taps it: dragging down the page took some three and a half minutes of that journey (issue #1294).
Each of the stage's two clones, the Debug one and the Release one, is booted and left until its own processes are quiet before anything is measured on it (`ios/Tools/settle_simulator.py`): until they use under half of one core over 30 s, or for at most 15 minutes, after which it measures anyway and the run's log says the clone did not settle.
A reading counts from when `ps` answers it, and one that took longer than 5 s starts the 30 s again: while a clone boots, `ps` once took 86 s, and a wait that dated its reading from when it asked called a clone settled at 39% of a core while it used 570%.
The clones come from a base that was never booted, and on its first boot a simulator goes on indexing its system apps' widgets, posters and App Intents after `simctl bootstatus` says it has booted: on 27 November 2026 a new iPhone 18 Pro's own processes used 5 to 8 of the Mac's 10 cores for its first 140 s.
`testLibraryAt2000Songs`, the first test on the Release clone, ran inside that time: its five runs read 0.43 to 0.67 s for the first open, where the same build reads 0.21 to 0.25 s on a settled simulator, and the stage failed at a median of 0.581 s against 0.263 s while 5,000 songs, measured after it, passed (issue #837).
`python3 ios/Tools/test_settle_simulator.py` checks the wait, and `test_nightly_stop.py` that each speed clone is booted before its tests start.
Other work on the Mac slows the readings too: a clone past its first-boot work read 0.47 to 0.62 s for the 2,000-song open while other builds kept the Mac's load average at 50 to 110.
So once its clone has settled, each of the two measurements also waits for the Mac to be free of other work, the run's own clones aside (`mac_quiet.py`: no other simulator booted, once those a task's run left booted 10 minutes ago or longer are shut down, no `xcodebuild`, `swift-build` or `swift-test` running, at least half the CPU idle over 10 s, 8 GiB of memory available at normal pressure), for at most `PL_NIGHTLY_QUIET_WAIT` seconds (900); a Mac still busy then is measured anyway, and the speed row's detail opens with why it was busy, with the verdict unchanged.
On 6 December 2026 a run on request measured while other tasks loaded the Mac: the first open read 0.587 and 0.641 s at 2,000 and 5,000 songs and each tab switch twice its usual time, where on the idle Mac main read 0.229 s at both sizes, with a Songbook of 402 songs and of 1,013 alike (`test_mac_quiet.py` checks the wait, `test_speed_baseline.py` the row).
Library builds its list, tabs, tags and search text once per edit of the store, and again once a listed catalog song's licence ends (`Store.library`, `SongsReadModel`), and a song keeps its own tags, read from its chart when the chart is set; before, the tag cache held 4,096 charts and past that every redraw parsed every chart again (5,000 songs: 0.85 s a letter, 1.9 s the first open).
Every list of songs asks that one model for ids and one count (`docs/ARCHITECTURE.md`, "The songs read model"), `PLList` draws every list that grows with the church, and `python3 ios/Tools/check_lazy_lists.py` (run by hand, tested by `test_check_lazy_lists.py`) fails a `ForEach` over a store collection, or a local set from one, outside it.
A Debug build is several times slower, so run the test on Release when trying it by hand.
A change to one screen measures only that screen's journeys (issue #1294): `sh ios/Tools/nightly_ui_tests.sh --here --speed-journeys testSongEditorChartTyping,testSongEditorTitleTyping --no-post` runs only the speed stage with those tests of `PerformanceUITests`, on the same build, clone and waits as in the full run, so the values compare with the saved ones.
It leaves out the build and the clone that none of the listed journeys needs, holds the row to the listed journeys' measurements, and refuses a name it does not know, before it builds anything, with the names there are; with no list the stage runs them all, and only such a run saves a baseline.
`python3 ios/Tools/test_nightly_speed_journeys.py` checks this with stand-ins and no simulator.
`nightly_ui_tests.sh --here --save-speed-baseline` runs only that stage and rewrites the baseline from that one run: do it after a change that moves a speed on purpose, and commit the file.
This, `--here --only speed` and `--here --speed-journeys` count toward the change's limit of UI test minutes, the last with its own journeys alone, and are refused over it before anything is built.
The launch time of the Mac that runs the full run moves with its other work (4.5, 5.9 and 6.0 s in three runs one afternoon, 5.3 to 5.7 s in trial runs, against 4.078 s from one quiet run: issue #740), so there record the baseline from several runs under its ordinary load: run `nightly_ui_tests.sh --here --only speed --no-post` three times (with `PL_NIGHTLY_HOME` set to a scratch folder), then `python3 ios/Tools/speed_baseline.py save <run>/speed.xcresult,<run>/speed-tabs.xcresult ... ios/Tools/speed_baseline.json`, one pair of bundles for each run; each measurement is the median of the runs' medians (`python3 ios/Tools/test_speed_baseline.py` checks this).
The run stops at once when a run holds the lock (taken before the run's folder is made, so a start that finds a run going leaves nothing behind).
A run with the iPhone UI stage also stops at its start, with status 4 and before anything is built, on a Mac without a simulator runtime of the approved pictures' iOS version: it names the version and the command that installs it, and leaves no run folder and no result, so the same commit can be run once the runtime is there (`--only` with other stages does not need it).
A full run of `origin/main` stops at once, before it makes a run folder, a lock or a simulator, and writes no result, when the newest `origin/main` already has a `result` file (passed or failed) in `runs/*/result` (PLS-675); `--again` runs it anyway, and a `--here`, `--ref` or `--only` trial never skips (`test_nightly_stop.py` checks this).
Each UI stage uses one simulator by default (PLS-684, issue #716): all its suites in one pass with `-parallel-testing-enabled NO`.
The iPhone's and the iPad's stages run one after the other, so one UI simulator is in use at a time (PLS-1154): side by side on a Mac still loaded from the Thread Sanitizer stages, single accessibility snapshots of the iPad's stalled 37 to 40 s on the night of 19 December 2026 and ended `testStartOverPutsEveryDisplayChoiceBackAsOnANewInstall` and a FirstRun session-ending test in "Timed out while evaluating UI query", though both passed alone.
The cost is a longer run, bounded as before by the total limit; whether the iPad's stage then finishes before that deadline is unverified until a full run has shown it.
Each stage shuts its clones down as soon as it ends, and the run's cleanup deletes them (issue #795): `xcodebuild` leaves the simulator it tested on booted, and until November 2026 every clone stayed booted until the cleanup, so during the speed stage of a run on the 24 GB Mac five were booted (the live sync tests', the journey's two, the speed stage's and the tab switches') and memory reached the warning level.
Now only the clones of the stages running are booted: the journey keeps its leader's and member's from phase to phase and shuts the member's down before E, and each UI stage shuts its own down when it ends, before the iPad's boots by default, or while the other runs on side by side.
On a Mac with 24 GB (one the run has used) a trial with two simulators put memory at the warning level for about 2 hours; four, the two workers a device had since PLS-675, do not fit.
Side by side with more workers, a run took about 2 hours 50 minutes, against about 4 hours 35 minutes with one simulator for the iPhone and then the iPad; the December 2026 nights, one worker side by side, took 4 hours 38 minutes to 5 hours 7 minutes, and one after the other they take longer still.
`PL_NIGHTLY_UI_WORKERS=<n>` (more than 1) brings back the faster shape for a bigger Mac: every suite except `FirstRunUITests`, `LineupServerGroupUITests`, `OwnerAdminUITests` and `LicensedCatalogUITests` with `-parallel-testing-enabled YES -parallel-testing-worker-count <n>` (xcodebuild clones the stage's simulator for each further worker), then those four, which share the stage's one server, with parallel testing off, as a second row named `... , local server suites`.
A `PL_NIGHTLY_UI_SELECTION` narrower than the whole bundle runs the first pass alone.
Keeping the Mac's folders small (PLS-684): each run deletes its derived data (the build's, the Speed build's and the iPad's copy) when it ends, on every exit path, and keeps its result bundles, logs and summary; the next run deletes the derived data of any run a kill left it in, and a run older than `PL_NIGHTLY_KEEP_DAYS` days (14) keeps only `result` and `summary.md`, so `release.py upload` still counts its pass.
A kill also leaves the run's checkouts in the nightly folder, `src-<stamp>` of the app and `backend-<stamp>` of the backend, still worktrees of their clones, so the next run removes those too, with their registration in the clone each one's `.git` file names, whether git left one locked (as `git worktree add` keeps a checkout until it is done) or its clone no longer lists it (issue #1103: on 7 December 2026 one Mac's nightly folder held three backend checkouts of 2.6 GB each and their app checkouts, from runs killed on 29 November and 6 December; `python3 ios/Tools/test_nightly_checkouts.py` checks it).
A run keeps 2.5 to 3.6 GB of derived data until it ends.
A full run tests `origin/main` with the scripts of the clone it is started from, so before it the script fast-forwards that clone to `origin/main`, only when it is clean, on `main` and no run holds the lock, and starts again from the new files when `ios/Tools` changed; a trial never moves it (`test_nightly_stop.py` checks the simulator count, that each stage's clones are shut down when it ends, the cleanup and the fast-forward).

Before either UI stage starts its tests, the run boots the iPhone's clone and then the iPad's, and waits each time until that clone's own processes are quiet (`settle_simulator.py`, as for the speed stage; issue #1053).
A test runner's first start loads Accessibility on its main thread, and XCTest ends the runner when that takes over 70 s.
Until December 2026 xcodebuild booted the two never-booted clones at once and started the runners about 3 minutes later, while both still did their first-boot work.
Across 53 runs the runners' Accessibility load took a median of 16 s on the iPad and 14 s on the iPhone, and 11 iPad runs took 45 s or more; on the settled speed clones the same step took a median of 3 s and at most 38 s.
On 6 December 2026 the iPad's took over 70 s and XCTest aborted the runner before its first test (`handleStalledWait`), so no iPad suite gave a result.
`test_nightly_stop.py` checks that, side by side, both UI clones are booted before either UI stage starts, and `python3 ios/Tools/test_nightly_ui_lanes.py` that by default the iPad's stage starts and boots its clone only after the iPhone's has ended, and that a stop records both.

The tuner suites (PLS-845, PLS-848) are described in the comments at the top of their test files, starting with `TunerFixtureTests.swift`; the unit ones all run in the unit run with no setup.

The tuner's microphone question and Tuner UI suites are described in the comment at the top of `TunerUITests.swift`.

Live tests on this Mac (`ios/Tools/with_local_server.sh <command>`): the live sync tests, the first-run UI tests, the lineup-server UI tests and the two-device journey run against the backend's server, started on a free port of 127.0.0.1 with a database made for that run alone in the backend's test Postgres (docker container `praiselineup-test-pg`), so they never touch the church's songs on the shared test server and two runs never meet.
It migrates that database (`Run migrate`) before it starts the server, because the server answers `/health` while its own start-up migrations are still running: the command starts only once every table is there.
The Postgres runs in Rancher Desktop's Docker engine, which does not start at login: when Docker does not answer, the script opens Rancher Desktop hidden, without changing its settings, waits for Docker for five minutes at most, and leaves it running, since another run may be using the same Postgres (`python3 ios/Tools/test_with_local_server.py` tests this with stand-ins for Docker and Rancher Desktop).
The script runs the backend at the commit `ios/Tools/backend-commit` pins, so a test run does not depend on what the backend clone has checked out: it checks that commit out into a scratch clone of its own (`PL_BACKEND_CHECKOUTS`, default `~/Library/Caches/PraiseLineup/backend-checkouts/<commit>`), fetching it from the source clone (`PL_BACKEND_SOURCE`, default `~/Dev/github.com/rojcarranza/praiselineup-backend`) when that clone lacks it, and stops, naming the commit, when it cannot be had; raise the pin in the same pull request that needs a newer backend (`PL_BACKEND_PIN_FILE` names another pin file, for the tests).
A new pin also needs the pretend server compared with it (`sh ios/Tools/with_local_server.sh sh proofs/cases/app/same-answers.sh`, which writes `proofs/cases/app/compared.txt`), or the push is refused.
`GET /version` on the server it starts names the commit it was built from.
Setting `PL_BACKEND_DIR` skips the pin and uses that checkout as it is, as the full run and `--here` do.
It builds the server from that checkout, in a folder that outlives the checkout (`PL_SERVER_SCRATCH`, default `~/Library/Caches/PraiseLineup/server-build`), so a fresh checkout fetches no package from GitHub while `Package.resolved` is unchanged, and stops a build after `PL_SERVER_BUILD_SECONDS` (default 1200); it starts `slow_proxy.py` in front of the server, runs your command with the addresses in environment variables (the lineup-server tests get the proxy's, and `TEST_RUNNER_PL_SLOW_RULES` its rules file), then stops both and drops the database.
With `PL_BACKEND_DIR` set, it stops, naming the clone, when that checkout is on a branch that is behind its `origin/main` (such a clone lacks routes the app's tests need and fails them as if the app were broken): update the clone, or set `PL_ALLOW_STALE_BACKEND=1` to test it as it is; a detached checkout, as the full run makes of `origin/main`, is tested as it is (`test_with_local_server.py` checks this).
For example `sh ios/Tools/with_local_server.sh xcodebuild ... -only-testing:PraiseLineupTests/SyncLiveTests test`.
The local server has no APNs key, so the journey's push banner comes from `xcrun simctl push` (see `TwoDeviceJourney` above).
