# Praise Everywhere iOS app: Technical Specification (v1)

| | |
|---|---|
| **Repository** | `rojcarranza/Praise-Everywhere` (the frontend) |
| **Backend** | `rojcarranza/praise-everywhere-backend` (proposed name, PRD Q14), described in its own `docs/TECH-SPEC.md` |
| **Owner** | Roj Carranza |
| **Status** | Draft, round 7. The backend is a Swift server (Vapor) on free hosting. Song toolbar and chord diagrams spelled out (section 9); metronome on every song screen (section 8); fit to one screen, columns, appearance and song notes (section 9). Parked while the PRD is finalized. Not built yet. |
| **Date** | 2026-10-27 |
| **Companion** | [PRD.md](PRD.md) |
| **Old system** | Worship Lineup is not changed, connected or read. The church's songs come from its own SongSelect chord sheets (section 15). |

Labels: **Fact** comes from a source in section 22. **Inference** is a design judgement or an estimate.

---

## 1. Overview and principles

A native SwiftUI app for iPhone and iPad. It is a client of the Praise Everywhere backend, a Swift server on Vapor (PRD Q13), which owns the data, the access rules and notifications.

1. **The backend is the security boundary.** The app hides what a role cannot do, but the server's access checks decide.
2. **ChordPro is the single source of truth.** A song is stored once; every view (key, capo, Nashville, lyrics only, arrangement) is computed on the device.
3. **Sunday never breaks.** Stage mode reads only the local store. No network is needed on Sunday.
4. **No silent destructive operations.** Revisions on every chart save; archive instead of delete; "your version or theirs" on conflicts.
5. **No GPL in the app.** ChordKit is new Swift code; ChordSheetJS is GPL-2.0-only (source 1).
6. **One door to the backend.** Features call `ChurchStore`. Only `Packages/Backend` imports the generated API client.
7. **Free in v1.** No StoreKit, paywall or purchase code.

---

## 2. Stack

| Layer | Choice | Why |
|---|---|---|
| Language and UI | Swift 6, SwiftUI, Observation; iOS and iPadOS 27.0 minimum, built with Xcode 27.1; Liquid Glass through `glassEffect` with no older fallback | Native performance and Apple frameworks. Assumption: the team's devices run 27.0 or later |
| Type | Figtree (text) and Newsreader (large titles), static TTF files with their OFL texts in the app bundle (`ios/PraiseEverywhere/DesignSystem/Fonts`) | The design system's choice (PRE-9). Figtree is generated from its OFL variable source, because the delivered woff2 held a single weight |
| Design tokens | `ios/Tools/generate_tokens.py` turns `design-system/delivered/tokens/*.css` into `DesignTokens.generated.swift`; a unit test re-reads the CSS and fails on any difference | One source for colours, sizes and timings |
| Backend client | `PraiseAPIClient`, generated from the backend's `openapi.yaml` by Apple's Swift OpenAPI Generator, with its URLSession transport (sources 6 and 11) | The app and the server share the same generated types |
| Local store | SQLite through GRDB (Inference) | Explicit SQL for the offline store and the outbox |
| Audio | AVAudioEngine; AVAudioUnitTimePitch; AVAudioPlayerNode | Sample-accurate click, tuner input, key and tempo change on owned audio (source 2) |
| Chord engine | `ChordKit`, new Swift package | No GPL dependency (source 1) |
| Chord diagrams | chords-db JSON (MIT, source 1), bundled | Open fingering data |
| Sign-in | AuthenticationServices (Sign in with Apple) | The Apple token is exchanged for the server's session token (backend spec section 9) |
| Push | APNs registration; tokens sent to `PUT /devices/{token}` | Sent by the backend; a push also triggers a fetch |
| Calendar | EventKit | Writes the member's services into their own calendar |
| Analytics | TelemetryDeck Swift SDK | Anonymous signals; no personal data (source 3) |
| Focus | App Intents `SetFocusFilterIntent` | The only Focus hook apps get (source 4) |
| Session token storage | Keychain | Never in user defaults or files |
| Android later | Skip (free and open source since January 2026, source 5) | Reuses SwiftUI code on the same backend |
| CI | Xcode Cloud (Inference) | Included hours with the developer membership |

---

## 3. Architecture

```
+--------------------------------------+        +--------------------------------------+
| Praise Everywhere (iPhone, iPad)     |        | praise-everywhere-backend            |
| repo: Praise-Everywhere              |        | Swift server (Vapor)                 |
|                                      |  HTTPS |  Google Cloud Run, Netherlands       |
|  Features: Sunday, Library,          | <----> |                                      |
|  Practice, Team, Settings, Admin     |  JSON  |  openapi.yaml: one contract          |
|                                      |        |  Access checks on every route        |
|  ChurchStore (interface)             |        |  Sign in with Apple, session tokens  |
|   Backend: PraiseAPIClient           |        |  /changes feed, song versions        |
|     (generated from openapi.yaml)    |        |  Daily cleanup of old prayer posts   |
|   SyncStore: GRDB + outbox           |        |                                      |
|  ChordKit | PracticeAudio            |        |  Postgres: Neon, Frankfurt           |
+--------------------------------------+        +--------------------------------------+
     |           |            |              ^               |
     v           v            v              |  push says    v
  EventKit   TelemetryDeck   Focus filter    +-- "fetch" -- APNs
 (calendar)  (anonymous)     (Worship)                (notifications)

+--------------------------------------+
| Worship Lineup web app + database    |
|  UNTOUCHED. Songs read once from a   |
|  downloaded file (section 15).       |
+--------------------------------------+
```

---

## 4. Repository layout

```
Praise-Everywhere/
  App/                          # app target, entry, navigation (tab bar, iPad sidebar)
  Packages/
    Domain/                     # models, roles, rules as pure functions
    ChordKit/                   # parse, transpose, capo, Nashville, arrangement
    PracticeAudio/              # metronome, tuner, own-audio player
    Backend/                    # ChurchStore over the generated PraiseAPIClient; session token in Keychain
    SyncStore/                  # GRDB schema, outbox, change fetch
  Features/                     # Sunday, Library, Practice, Team, Settings, Admin, Onboarding
  docs/                         # PRD.md, TECH-SPEC.md
```

Rule: views and features call `ChurchStore`. Only `Packages/Backend` imports `PraiseAPIClient`, pinned to a backend release tag.

---

## 5. Modules

| Module | Responsibility |
|---|---|
| Domain | Church, Team, Member, Song, Lineup, Rota, Post; role rules as pure functions with unit tests |
| ChordKit | ChordPro parse; transpose with correct sharps and flats; capo; Nashville; lyrics only; arrangement expansion; credits directives |
| ChordDiagrams | Guitar fingerings and alternatives per chord from chords-db, bundled so they work offline; a sheet when a chord is tapped (a long press in stage mode); with a capo, the shape played |
| SongView | The shared toolbar for song chart, practice song and stage mode: key picker, capo, lyrics only, metronome, Nashville, diagram strip, text size; applies the personal or team key (PRD 6.1 C). The metronome bar drives beat lights and auto-scroll from the click's beat callbacks. Also Fit, Columns, A− and A+, and the Notes switch |
| FitLayout | A custom SwiftUI `Layout` that places sections in one or two columns and finds the largest text size at which the whole song fits (section 9) |
| SongNotes | Notes anchored to a section and line; private or shared; shown beside their line; hidden by one switch |
| PracticeAudio.Metronome | Lookahead scheduling on the audio clock, accents, count-in, tempo map per lineup, background audio |
| PracticeAudio.Tuner | Microphone input tap, YIN pitch detection, cents display |
| PracticeAudio.Player | Owned audio file, key change -12 to +12 semitones, tempo 50% to 150%, A-B loop (source 2) |
| Backend | `ChurchStore` methods over the generated client; session token handling; maps server errors to messages |
| SyncStore | Local tables, outbox, one-call change fetch from `/changes?since=`, conflict prompts |
| Stage | Full-screen lineup, idle timer off, page turns by swipe and keyboard, long press for a chord diagram, Focus filter |
| Feed | Posts, praying reactions, report, block |
| Admin | Owner-only screens for announcements, flags, config and church status |

---

## 6. Local store and sync

- **Kept on the device:** every lineup of the member's churches published in the last 14 days and the next 30 days, all songs those lineups use, the member's preferences, and the starter library.
- **Fetching:** on launch, on returning to the app, on pull-to-refresh, and when a push arrives. One call to `/changes?since=` returns every changed or deleted row since the last sync. There is no live connection, so the app uses no battery while idle (Inference).
- **Writes:** saved locally first, then sent from an outbox in order when online.
- **Conflicts:**
  - Small fields (ready marks, tempos, notes): last write wins.
  - Chart text: the app sends the song with the version it started from. If the server answers that a newer version exists (409), the app shows "your version or theirs". Both are kept as revisions.
- **Stage mode** reads only the local store, so Wi-Fi never matters on Sunday.
- **As built (piece 6, `ios/PraiseEverywhere/Sync`):**
  - The outbox holds markers that name a thing (a song, a Sunday's lineup, a ready mark), not request bodies; the body is built from the store when sent, so repeated edits coalesce. Pending local changes win over pulled rows.
  - The loop also runs every 30 seconds while the app is open, and 1.5 seconds after a change is queued. A push, while the app is open or when tapped, runs one round too (piece 7).
  - `/changes` lags 2 seconds, so rows can arrive twice and merging is idempotent. The app also reads `/starter-songs`, the team feed and `/blocks` on each round.
  - The server's starter library is empty, so a bundled hymn becomes a church song the first time a lineup uses it. The Sunday link is kept in the server's `notes`.
  - Offline or a 5xx keeps the queue; a 4xx drops that change and Settings shows the refusal; a 401 signs out.
  - A new song's first save carries `clientID`, a key of its own kept until the server answers, because the request can reach the server after the app's 20-second timeout. The server answers a repeated key with the song it stored. If that copy is older than the song on the phone, the phone's words go as an ordinary `PUT`.
  - A new Sunday's first save carries a `clientID` the same way. The server answers a repeated key with the Sunday it stored. If that copy's link or script note is older than the phone's, they go as an ordinary `PATCH`.
  - Not synced: song notes (no app screen yet) and auto-scroll (device only). Past Sundays are not shown while synced.
- **Backend version:** the app reads the minimum app version from the server at launch and asks for an update when it is too old.
- **Slow first request:** after idle time the server takes a few seconds to wake (backend spec section 3). The app shows its stored data at once and syncs in the background.

---

## 7. Sign-in and accounts

- Sign in with Apple through AuthenticationServices. The app sends Apple's identity token to `POST /auth/apple`; the server verifies it and returns its own session token, kept in the Keychain.
- Email one-time codes come with Android (backend spec section 9). Sign in with Apple is enough for iPhone and iPad.
- Onboarding: create a church or join with a link or 6-character code; confirm age 16 or older (PRD Q6).
- Delete my account calls `DELETE /me`, then clears the local store and the Keychain (App Store rule 5.1.1(v), source 7).

---

## 8. Audio

**Metronome**

- An AVAudioEngine graph with a player node fed pre-rendered click buffers, scheduled ahead on the audio clock, not on timers.
- Accent patterns per time signature; count-in of 1 or 2 bars; a tempo map that follows the lineup order.
- The background audio mode keeps it running when locked. Worship Drummer plans the same behaviour (source 8).
- **On every song screen** (PRD 6.1 C): one shared metronome service plays while the chart stays on screen. It posts each beat's audio time to the UI, which flashes the beat lights on the display frame nearest that time, so the lights match the sound, not a timer (Inference).
- **Practice tempo:** a personal tempo per song, stored in the member's song preferences; the lineup's tempo stays the team's.
- **Auto-scroll:** while the click plays, the chart scrolls at the member's speed for that song (lines per minute), paused by a tap. It does not need to know where each chord falls.
- **Chord lights on the beat (v1.1, PRD Q16):** needs beats per chord. The song editor would store them in ChordPro grid sections, which the backing band reads too (Inference: check the ChordPro grid syntax when v1.1 starts).

**Tuner**

- Microphone input tap at 44.1 or 48 kHz, YIN pitch detection on 2,048-sample windows, nearest note and cents.
- Asks for microphone permission only when the tuner first opens.

**Own-audio player**

- Imports from the Files app (MP3, M4A, WAV, AIFF), copied into the app's private storage and never uploaded.
- Signal path: AVAudioPlayerNode, then AVAudioUnitTimePitch (pitch -1,200 to +1,200 cents; rate 0.5 to 1.5), then the main mixer (source 2).
- A-B loop by sample frame.
- Apple Music and Spotify tracks cannot be used (DRM; no audio access, sources 9 and 10).

**v1.1 backing band (design ahead)**

- AVAudioSequencer with AVAudioUnitSampler instruments (bass, kit, pad), driven by ChordKit's chord timeline and a small library of worship style patterns.
- Estimate: 8 to 12 focused weeks (Inference).

---

## 9. Chord engine (new)

1. Write the test cases first, from music theory and real charts:
   - all 12 keys, with sharps or flats chosen by the key;
   - slash chords, F sharp and G flat, D flat;
   - capo shapes and Nashville numbers;
   - section and repeat expansion.
   - The old web app's test list may be read as a checklist of cases. No code is copied.
2. Write `ChordKit` until every case passes.
3. View settings come from the member's own preferences: a personal key on library songs, a personal key override on lineup songs (shown with a "Not the team key" badge), capo, lyrics only and text size. They are stored on the server so they follow the member to the iPad, and never change the shared song or lineup.
4. Each chord is a tappable element that knows its spelled name and, with a capo, its shape name, so the diagram sheet looks up the right fingering.
5. Credits directives: `{title}`, `{artist}`, `{composer}`, `{lyricist}`, `{copyright}`, `{ccli}`. Import maps them to song fields instead of dropping them; the SongSelect PDF reader writes them from the sheet's header and footer (section 15).
6. **Fit to one screen** (PRD 6.1 C): the song is laid out as whole sections. FitLayout measures each section at a candidate text size, tries one and two columns, and binary-searches the largest size at which every section fits in the visible area, never below the person's smallest size. Sections stay whole unless one is taller than a column. Repeats render once, then as a one-line reference. Lyrics only, hidden notes, rotation and a size change rerun the fit. If nothing fits at the smallest size, the layout falls back to pages.
7. **Text size:** A− and A+ step the size and turn Fit off for that song; both are stored in the member's song preferences.
8. **Appearance:** Automatic, Light or Dark through `preferredColorScheme`, stored on the device, with a separate choice for stage mode. Chords, lyrics and notes use colours checked for contrast in both.
9. **Song notes:** stored apart from the ChordPro text, anchored by section index and line index, so editing the chart never edits a note. If a chart edit removes the line, the note moves to the start of its section. Private notes sync only to their author's devices.
10. Fixtures live in `Packages/ChordKit/Tests/Fixtures/` as ChordPro input and expected output.

---

## 10. Stage mode, Focus and pedals

- `UIApplication.isIdleTimerDisabled = true` while the app is on screen, stage mode included, so the screen never locks while someone plays; auto-lock returns once the app goes to the background.
- Page turns: swipe, tap zones, and hardware keys through SwiftUI key handling. Bluetooth page turners send arrow or page keys.
- Leaving stage mode takes a deliberate gesture, so a bumped screen never exits (PRD section 7.3).
- **Focus filter:** a `SetFocusFilterIntent` named "Worship". When the person's Worship Focus is on, the app opens to stage mode and hides feed badges. Apps cannot turn a Focus on (source 4).
- **One-time guided setup:** a screen walks the person through a Shortcuts personal automation, "When Praise Everywhere is opened, set the Worship Focus on" (Inference: uses the standard Shortcuts app trigger and Set Focus action).

---

## 11. Notifications and calendar

- **Push:** the app registers with APNs and sends its token to the server. The backend sends: lineup published, rota change, announcement, new post in my team. Each push makes the app fetch changes. Members mute each kind in Settings.
- **Calendar (EventKit):** when a member turns on "Add my services to Calendar", the app asks for calendar access and writes one event per service they are scheduled for, with the lineup name and their role. It updates or removes those events after a rota change. Updating needs full access; write-only access (iOS 17) may not read events back (Inference, check in R1).
- **As built (piece 7, `ios/PraiseEverywhere/Notifications`):**
  - Settings > Notifications asks for permission when the person taps Turn on, and mutes four kinds on the device: lineup published, rota changes, announcements and team posts (devotions and prayer requests). The phone's token goes to `PUT /devices/{token}` with `environment` (sandbox in a debug build) and `muted`, again when the mutes change, and is removed with `DELETE` on sign-out. While the app is open a muted push shows no banner; every push, muted or not, runs a sync round, and a tap opens Sunday or Team.
  - The server sends `kind: lineup`, `kind: rota` and `kind: post` pushes, with the post kind in `postKind`. It keeps `muted` for each phone and sends that phone nothing of a muted kind, so a muted kind stays silent while the app is closed too (backend TECH-SPEC section 3d). The server sends through Apple with the key in Infisical (backend TECH-SPEC section 8), and `PushDeliveryUITests` proves a member receives each kind with the app closed, on request.
  - Calendar: one event per upcoming service the person has a part in, titled `<team> · <parts>`, 90 minutes long, in the default calendar, with full access. The events the app wrote are remembered on the device (service id to event id), changed in place after a rota change, removed when the part goes, and all removed when the switch is turned off. Only a church on the server is written: after Sign out, Delete my account or leaving a church the upcoming events are removed, and the sample schedule never reaches the calendar. Past services are left alone.

---

## 12. Feed moderation in the app

- A word filter before posting.
- Report and block from each post's menu.
- The leader's review queue in Members and teams.
- A contact address in Settings and on the App Store page (rule 1.2, source 7).
- A "keep after 30 days" switch on prayer requests; the backend deletes expired ones.

---

## 13. Owner admin screens

- Visible only when `/me` says the signed-in account is the app owner. The server checks again on every admin route.
- Screens: announcements, maintenance message, minimum app version, feature switches (global and per church), blocked churches, usage counts from `/admin/stats`.

---

## 14. Analytics

- TelemetryDeck signals: screen opened, practice started, stage mode used, lineup published.
- Never song titles, post text, names or user ids.

---

## 15. Song file import (SongSelect PDF and ChordPro)

- **Add song › Import song files** takes SongSelect chord-sheet PDFs, ChordPro files or whole folders from the Files app (`Import/SongImport.swift`). Files are read where they are, inside their security scope; nothing is copied.
- `Import/SongSelectPDF.swift` reads a SongSelect PDF's text layer with PDFKit: the title, writers and the `Key - E | Tempo - 125 | Time - 4/4` line from the header; sections, chords and lyrics from the body, in one or two columns, each chord placed over the syllable the sheet drew at the chord's left edge; the copyright, the CCLI song number (`CCLI Song #` in English sheets, `CCLI Lied #` in Dutch ones) and the licence number from the footer, which ends the song even when another document follows in the same file. A reading is complete only with a title, key, CCLI number, copyright and chords; anything less (a picture for a body, a missing footer, a hand-made sheet) is named in the review and never saved.
- The review (`ImportReviewScreen`) lists one song per CCLI number: several keys of one song become one song in the first file's key, with the other keys named. Songs already in the library are marked and not saved again, so importing the same files twice adds nothing. Save adds the new songs to `ChurchStore` with the writers, copyright, CCLI song number and licence as credits.
- ChordPro files go through the ChordPro parser; the credits directives of section 9 become song fields and credits.
- The owner's church songs are its Worship Chords folder of SongSelect sheets (193 files, 140 songs), imported this way; nothing in Worship Lineup is read (PRD Q12), and the backend's `scripts/worship-lineup-import` is not needed for them.
- `SongImportTests` read that folder in place on the owner's Mac (`PE_WORSHIP_CHORDS` points elsewhere) and are skipped where it is absent. No song file, lyric or chart from it is committed (CCLI licence).

---

## 16. Testing

| Layer | What | When |
|---|---|---|
| ChordKit unit tests | Fixtures for all 12 keys, slash chords, capo, Nashville, arrangement | Every change |
| FitLayout | The 30 starter hymns laid out on iPad and iPhone screen sizes: whole sections, never below the smallest size, two columns chosen when they fit at a larger size | Every change |
| Domain unit tests | Role rules, expiry, sync ordering | Every change |
| PracticeAudio | Click timing drift under 1 ms over 10 minutes (offline render test); time-pitch settings; beat callbacks match the rendered clicks | Every change |
| Import | The church's SongSelect folder read in place on the owner's Mac: 193 files, 188 complete charts with every chord on its syllable, 140 songs, one per CCLI number, importing again adds none, unreadable files named; a ChordPro file keeps its credits | Every change on that Mac; skipped elsewhere |
| SyncStore | Outbox order, conflict prompt, offline reads, against the backend run locally with Postgres in Docker | Before each TestFlight |
| UI tests | Stage mode with networking off; onboarding with an invite code | Before each TestFlight |
| Manual | Two accounts in one church; a Bluetooth pedal; a real Sunday at the owner's church | Each release |

---

## 17. CI and release

- Xcode Cloud builds and tests every pull request and sends a TestFlight build from `main` (Inference).
- Each TestFlight build pins the `PraiseAPIClient` release tag it was tested against in `Package.resolved`.
- Releases: TestFlight internal (the owner's church), then external TestFlight (interview churches), then the App Store.
- Feature switches ship code dark, then switch on per church.

---

## 18. App work with effort

Focused weeks are about 40 hours each (Inference). Backend milestones B1 to B4 are in the backend spec; the PRD's release totals include both.

| Release | App work | App focused weeks | With backend |
|---|---|---|---|
| R1 Your church on TestFlight | Sync and offline store (2 to 3); ChordKit (2 to 3); library, editor, song file import (3 to 4); charts (1 to 2); fit to one screen, columns, text size and appearance (1 to 1.5); song notes (0.5 to 1); lineups, rota and calendar (2 to 3); stage mode (1 to 2); metronome on every song screen, with beat lights and auto-scroll (1.5 to 2.5) | 14 to 22 | 19 to 29 |
| R2 App Store | Onboarding polish (0.5 to 1); admin screens (0.5 to 1); analytics, privacy texts, App Review (1.5) | 2.5 to 3.5 | 3 to 4.5 |
| R3 Practice and feed | Tuner (1); own-audio player (1.5 to 2); ready marks (0.5); feed and moderation (1.5 to 2.5) | 4.5 to 6 | 5.5 to 8 |

---

## 19. Technical risks

1. **Long calendar time at 5 hours a week.** Mitigation: three releases; R1 replaces the web app for the owner's church first.
2. **App and backend drift apart.** Mitigation: both are generated from one `openapi.yaml`; the app pins a client release tag.
3. **Audio timing on older iPads.** Mitigation: buffer scheduling on the audio clock; test on the team's oldest iPad.
4. **Offline edits collide.** Mitigation: song versions, a 409 answer and revisions.
5. **Slow first request after idle time.** Mitigation: stored data shows at once; sync runs in the background.

---

## 20. CLAUDE.md seed for this repository

- Read `docs/PRD.md` and `docs/TECH-SPEC.md` first. They are the source of truth for scope.
- The backend lives in `praise-everywhere-backend`. Never write SQL or server code here. API changes start in its `openapi.yaml`.
- Never change the Worship Lineup repository or its database.
- Features call `ChurchStore`. Only `Packages/Backend` imports `PraiseAPIClient`.
- Keep the session token in the Keychain only.
- No GPL dependencies. ChordKit must pass its fixtures before any chord change merges.
- Stage mode must work with networking off. Run its UI test before every TestFlight.
- Keep song credits (title, writers, copyright, CCLI) on every import path.
- No personal data or content in analytics.
- Never commit keys, song exports or CSV files.
- Style for docs: no em dashes, short sections, plain language.

---

## 21. Open technical questions

- What is the oldest iPad the owner's team uses on Sundays?
- Does write-only calendar access allow updating events the app wrote? Check in R1.
- Can songs bought from the iTunes Store be read from the Music library for the own-audio player? Check on a device in R3.
- GRDB or SwiftData for the local store, after a one-day spike? GRDB is the default.

---

## 22. Sources

1. npm: chordsheetjs (GPL-2.0-only): https://www.npmjs.com/package/chordsheetjs ; chords-db (MIT): https://www.npmjs.com/package/@tombatossals/chords-db
2. Apple, AVAudioUnitTimePitch: https://developer.apple.com/documentation/avfaudio/avaudiounittimepitch
3. TelemetryDeck: https://telemetrydeck.com/comparison/mixpanel-alternative/
4. Apple, SetFocusFilterIntent: https://developer.apple.com/documentation/appintents/setfocusfilterintent
5. Skip open sourced (January 2026): https://www.infoq.com/news/2026/01/swift-skip-open-sourced
6. Apple, Swift OpenAPI Generator: https://github.com/apple/swift-openapi-generator
7. Apple App Review Guidelines: https://developer.apple.com/app-store/review/guidelines/
8. Worship Drummer: https://worshipdrummer.app/
9. Apple forums, Apple Music DRM: https://developer.apple.com/forums/thread/94329
10. Spotify quota modes: https://developer.spotify.com/documentation/web-api/concepts/quota-modes
11. Apple, Swift OpenAPI URLSession transport: https://github.com/apple/swift-openapi-urlsession
