# Architecture

Status: approved 2026-12-27

How the PraiseLineup iPhone and iPad app is built, what runs on the device, and how it talks to the server.
Checked against the code on 14 November 2026.
Product scope is in [VISION.md](../VISION.md) and [PRD.md](PRD.md); the full technical spec is [TECH-SPEC.md](TECH-SPEC.md), which this page summarises and cites by section.
The work still owed on the rules to prove is in [BUILD-PLAN.md](BUILD-PLAN.md).

The server is a separate repository: [praiselineup-backend](https://github.com/rojcarranza/praiselineup-backend) (private).
Its own documentation covers its routes, database, deploys and secrets.
This page only says how the app reaches it.

## The picture

```mermaid
flowchart LR
  subgraph Phone["iPhone or iPad (PraiseLineup app)"]
    UI["Screens: Sunday, Library, Practice, Team, Settings, Stage"]
    Store["Store: church.json in Application Support"]
    Sync["Sync: outbox and rounds"]
    API["APIClient (URLSession)"]
    KC["Keychain: session token"]
    Widget["Widget and Live Activity"]
    NSE["Notification service extension"]
    AG["App Group container: this-sunday.json, reminder-songs.json"]
    UI --> Store
    Sync --> Store
    Store --> Sync
    Sync --> API
    API --> KC
    Widget --> AG
    NSE --> AG
    UI --> AG
  end
  API -->|"HTTPS JSON"| Server["praiselineup-backend on Cloud Run, europe-west4"]
  Server -->|"push: a fetch is asked"| APNs["Apple Push Notification service"]
  APNs --> NSE
  Phone -->|"sign-in"| Apple["Sign in with Apple"]
  Phone -->|"sign-in, PKCE"| Google["Google sign-in"]
  Phone -->|"Listen, Spotify SDK and Web API"| Spotify["Spotify"]
  Phone -->|"Listen, MusicKit"| AppleMusic["Apple Music on device"]
  Phone -->|"timed lyrics of a song's recording"| LRCLIB["LRCLIB"]
  Phone -->|"a recording and its tempo, by title or Spotify link"| Recco["ReccoBeats"]
  Phone -->|"anonymous counts, signed in only"| TD["TelemetryDeck intake"]
  Phone -->|"crash and hang reports, anonymous"| Server
  Phone -->|"events written to"| EK["EventKit calendar"]
```

The Worship Lineup web app and its database are not connected to this app in any way ([TECH-SPEC.md](TECH-SPEC.md) section 15).

## The parts

| Part | Where | What it does |
|---|---|---|
| App target `PraiseLineup` | `ios/PraiseLineup/` | The whole app. Swift 6 language mode. Bundle `com.rojcarranza.praiselineup`. The unit-test and UI-test targets are also Swift 6. |
| Widget extension `PraiseLineupWidget` | `ios/PraiseLineupWidget/` | The This Sunday widget (small and medium) and the Lock Screen and Dynamic Island "now and next" Live Activity. Reads a file, makes no network call. Bundle `com.rojcarranza.praiselineup.widget`. |
| Notification service extension `PraiseLineupNotifications` | `ios/PraiseLineupNotifications/` | Rewrites a day-before reminder's text with song titles from `reminder-songs.json`. Bundle `com.rojcarranza.praiselineup.notifications`. |
| Share extension `PraiseLineupShare` | `ios/PraiseLineupShare/` | The share sheet entry "PraiseLineup" for a web page, a link or text (PLS-649). Safari runs `SharePage.js` in the open page and hands the result over; Chrome hands only the link, so the panel loads it in a hidden `WKWebView` (`SharedPageWebView`) and runs the same script. `SharedPage` picks the block with the most chord lines, the title, artist and stated key, and the app's own reader (`SongImport.textCandidate`) makes the song. The panel's state is one value, `ShareImport`, moved only by `handle(_:)`. Save writes the song to `shared-songs/` in the app group; the app adds it on launch and each return to the front (`Store.pickUpSharedSongs`). The app writes `add-to.json` (the library's name and look, the groups led with their looks, the ids and CCLI numbers already held) for the panel to read; the last Add to pick is kept in the group's user defaults. It links the ChordKit package and compiles the other files it needs by target membership (`Song` with its `SongLicence`, `SongImportText`, the hand-over types and the design system), not the whole app. Bundle `com.rojcarranza.praiselineup.share`, same App Group. The app target also bundles `SharePage.js` and uses `SharedPageWebView` for the song editor's Read this page (`Import/PageLinkRead.swift`), which loads a web address alone in the chart box and reads it as the panel does. |
| Unit tests | `ios/PraiseLineupTests/` and each package's `Tests/` | The app's tests (bundle `com.rojcarranza.praiselineup.tests`) run inside the app on a simulator; while building they can also run on the Mac with no simulator (`ios/Tools/no_simulator_tests.sh`); each package's own test target runs with `swift test` on the Mac, with no simulator. Both run from `ios/Tools/gate_unit_tests.sh` (the packages through `ios/Tools/package_tests.py`) and by hand. |
| UI tests | `ios/PraiseLineupUITests/` | Bundle `com.rojcarranza.praiselineup.uitests`. Run per suite, see [ios/README.md](../ios/README.md); each suite's description is the comment at the top of its file. |
| Local packages | `ios/Packages/` | `ChordKit`, `ChordDiagrams`, `PracticeAudio` and `Domain`, each a local Swift package with a test target of its own (table below); their own map file is `ios/Packages/.architecture.json`. |
| Shared code | `ios/Shared/` | Compiled into the app, the widget and the notification extension: the This Sunday snapshot, the reminder song list and the Live Activity's state. |
| Design system | `design-system/` and `ios/PraiseLineup/DesignSystem/` | Tokens are generated into Swift by `ios/Tools/generate_tokens.py`; fonts are bundled with their OFL licence texts. |

Local Swift packages in `ios/Packages/`, as built (each is Swift 6 for iOS 27, and for macOS 27 so that `swift test` runs its tests on the Mac; the app and the unit tests link all four, the share extension links ChordKit and Domain):

| Package | Responsibility |
|---|---|
| `Packages/ChordKit/` | ChordPro parsing, the chart's anchors (`InkAnchor`), chord mark kinds, song tags, the outcome of fitting a chart to a recording (`ChordFitOutcome`), transposing with sharps and flats, capo, Nashville numbers, arrangement, the SongSelect and paste readers' output. |
| `Packages/ChordDiagrams/` | Guitar and ukulele shapes from chords-db (MIT), bundled as JSON and corrected by `patch_chords.py`; a lookup that shows a fingering only when its notes are the chord's (`ChordShapes.swift`, reading the quality with `ChordKit/ChordQuality.swift`); and a piano keyboard worked out from the same reading. |
| `Packages/PracticeAudio/` | Metronome on the audio clock, tuner (YIN pitch), stage pad, and the backing band: `BandArranger` and `BandStyle` turn the chart's chords in time into drum hits, bass notes and pad chords, `BandSound` makes the bass and pad in code, and `BandLanes` plays them beside the click's drum lanes in `ClickPlayer` on the same sample clock. |
| `Packages/Domain/` | The models and the rules as plain functions: roles, schedule, chord marks, ink, song tags of songs, word filter, the looks of groups and libraries, group kinds, the library's rows. Its second target, `StarterSongs`, holds the starter songs (`StarterLibrary.json`, a resource), which the app links and the share extension does not. Its third, `SongForms`, makes up a song of every form from the parts a song can have and saves, moves and reads it back; only tests and the push check link it. Uses ChordKit and PracticeAudio; nothing here reads `Store`, the server's types or a screen, and it imports no SwiftUI, UIKit or PencilKit. |

Folders inside the app target, as built:

| Folder | Responsibility |
|---|---|
| `App/` | Launch, `AppDependencies` (builds the store, models and services from the launch arguments, live or for a UI test; no file outside `App/` reads `LaunchState`, `LaunchRoute` or `CommandLine`), root view, the tab bar and iPad sidebar, Stage opening (App Intents, the `praiselineup://stage` link), Focus filter, Live Activity start and end, screen-awake control, the erase of this device's choices (`DeviceErase`, TECH-SPEC section 7), and the three lists in the App Group once a group has left the phone (`AppGroupLists`). |
| `Store/` | `Store` (one observed value for each of eight areas of the church's state - songs, lineups, groups, ink and notes, practice, prefs, the sync queue and the sync times - over the one `SavedState` saved to `church.json`, in `StoreAreas.swift`; a screen is told to redraw only by a write to an area it reads; `GroupStore`, `SongStore` and `LineupStore` in `AreaStores.swift` answer the person, song and date reads from their own areas, and `Store` hands its methods to them) with its extensions by area, `SavedState` and `StoreFile`, the drawings and line notes it keeps, and the pieces of the models that need the store or the server's types. |
| `Sync/` | The outbox (`Outbox.swift`, one value: queued changes that name a thing, not a request body, and the one on its way), light and full sync rounds (a round keeps the group it started with and also sends every group's waiting changes), one first-save value per new item (`FirstSave.swift`), conflict handling. See [TECH-SPEC.md](TECH-SPEC.md) section 6. |
| `Account/` | `APIClient` (hand-written, no generated client), account and session state (`Session`: signed out, loading groups, no groups, in group, ended), profile photos (`ProfilePhotos.swift`), Sign in with Apple, Google sign-in, the Keychain session store, server choice, app status and banners. |
| `Screens/` | Every screen, including the song page, chart editor, stage mode, Settings, Members, Owner admin. |
| `KeyFinder/` | Key detection from a recording against the chart, in 12 keys. |
| `Listen/` | Spotify (App Remote SDK, its own sign-in), Apple Music (MusicKit), setlist playlists, new releases of the artists in a group's songs, LRCLIB's timed lyrics and a recording's tempo from ReccoBeats (`LRCLib`, `RecordingTempo`, `RecordingFinder` for a song with no Listen pick), from which each phone times a song by itself when it shows and ahead of time for the next lineup (`ChordTimer` runs the one-at-a-time queue `ChordTimingMachine` decides, `ChordKit/ChordFit` and `ChordKit/RecordingPace` fit the chart, and `ChordTimingStore` keeps what it found in the phone's caches, never synced; erasing the phone forgets it, with every Listen key `DeviceKeys` lists). `ChordKit/SongParts` turns the playing recording's timed lyrics into the part buttons on the Listen strip, the same for Spotify and Apple Music. |
| `Import/` | SongSelect PDFs (PDFKit), ChordPro files, pictures of sheets (Vision), document camera scans (VisionKit). One import run at a time is `ImportRun` (`ImportRun.swift`), held by the shell's `ImportRunHost`: Cancel, a Review button while an editor holds typed work, and the add target taken when the run starts. |
| `Notifications/` | Push registration and mutes, notification settings, reminder song file, calendar sync (EventKit, services and church events). Church events live in `Domain/GroupEvent.swift` and `Store+Events.swift` and sync through the same outbox as dates. |
| `Analytics/` | Four anonymous signals sent to TelemetryDeck, with no SDK. |
| `Diagnostics/` | MetricKit crash, hang, launch and disk-write reports, queued as files and sent anonymously. |
| `Purchase/` | Plus, a StoreKit 2 product. Off in every shipped build (`Payments.releaseEnabled` is `false`). See [TECH-SPEC.md](TECH-SPEC.md) section 22. |

Note on the layout: [TECH-SPEC.md](TECH-SPEC.md) section 4 describes a `Packages/` layout that was planned.
As built, four of its modules are local Swift packages in `ios/Packages/` (`ChordKit`, `ChordDiagrams`, `PracticeAudio` and `Domain`, the package table above), linked into the app, the share extension (ChordKit and Domain) and the unit tests; the folders above are in the app target.
Spotify's SDK is the only remote Swift package.

## Folder order

Each folder of the app target uses only folders below it in this list, lowest first, and the packages below them (item 5 of PLS-1091, steps one and two, and issue #1262).
The app is one Swift module, so the compiler does not enforce the order of its folders: `ios/Tools/check_folder_order.py`, run by hand, fails a new reference to a name declared in a folder above (`--report` counts them for each pair of folders).

1. `Import/` - song readers.
2. `Account/` - sign-in, the session and the server client.
3. `Diagnostics/` - crash and hang reports.
4. `Purchase/` - Plus.
5. `DesignSystem/` - tokens and components.
6. `Store/` - `Store` and its areas.
7. `Listen/` - Spotify, Apple Music, timed lyrics.
8. `Sync/` - the outbox and rounds.
9. `Notifications/` - push, reminders and the Calendar link.
10. `KeyFinder/` - key detection.
11. `Analytics/` - anonymous signals.
12. `Screens/` - every screen.
13. `App/` - launch, the root view and where a person is.

Below all of them are four local Swift packages in `ios/Packages/` (step two and issue #1262): `Domain` (the models and rules; uses ChordKit and PracticeAudio), `ChordKit` (ChordPro, chords, timing, song tags and the anchors of a chart), `ChordDiagrams` (guitar, ukulele and piano shapes; uses ChordKit) and `PracticeAudio` (click, pad, tuner and the backing band; uses ChordKit).
Each is built in Swift 6 language mode for iOS 27 and macOS 27 and uses nothing of the app, which the compiler enforces; what the app reads from a package is `public`.
`Domain`'s parts that needed a UI framework sit in the folder that draws them: the pages and forms on a draft (`showsDraft` in `Screens/DraftPage.swift`, `plForm` in `Screens/FormHost.swift`), the ink's PencilKit drawing (`Screens/Song/InkDrawing.swift`), the profile photo crop (`Account/ProfilePhotoCrop.swift`) and the launch's data root, which reads the app's build settings (`Account/LaunchDataRoot.swift`).
Middle folders still hold upward references from before the check existed (for example `Store/` reading Sync's types, and `Screens/` reading `App/`'s); `ios/Tools/known_findings.tsv` lists them per file, and a count may shrink but never grow.
To move a type down, move the declaration to the lowest folder that uses it, or split the part that needs a higher folder into an extension in that folder.

## State machines

The app's state machines (one thing with a few named states, such as first run, a setlist's phase or the click's owner) are listed with their states and moves in the map files `ios/PraiseLineup/.architecture.json` (the app) and `ios/Packages/.architecture.json` (the four packages), beside the top `.architecture.json`.
A change that adds or moves a machine updates that list.
The picture sheet's row walk (`Import/PictureSheet.swift`) is left out on purpose: it is a layout reader with no states a person would talk about.
The four rules every machine follows, and the plan that fixes the machines not yet built, are in [state-machines/build-plan.md](state-machines/build-plan.md) (details in [build-plan-details.md](state-machines/build-plan-details.md)).
The parts where people, phones, late answers or a restart can come between two moves are also written as TLA+ specs, which `ios/Tools/check_specs.py` checks: [state-machines/specs.md](state-machines/specs.md) says what each may never do, the faults they found and which machines have one.

## Data on the phone

| What | Where | Notes |
|---|---|---|
| Songs, dates, groups, own songs, preferences, ink, chord marks | `church.json` in Application Support | One JSON file, written atomically by `Store`. Every group is held in memory the same way, under `SavedState.groups` with the open one named by `openGroupID`; the file keeps its shape, the open group's rows beside the person's own fields and each other group under `parked` (TECH-SPEC section 6). A group other than the open one is saved under `rows` and carries the person it belongs to (`owner`); a file saved before reads the old shape once and writes the new one, and a file with no saved `sessionState` reads as the session its account implies. A file the app cannot decode at launch is moved aside, unchanged, as `church-unreadable-<UTC time>.json` in the same folder and a new store starts; a file it cannot read at all is left in place and nothing writes it that launch (`Store/StoreFile.swift`). Either is logged under subsystem `com.rojcarranza.praiselineup`, category `store`. Signing out for good deletes what was kept, and Start over `church.json` itself too, so a phone with no room to write the emptied store keeps no old one. A saved field a file from an earlier build may lack is a plain value that decodes a missing key as its default (`init(from:)` with `KeyedDecodingContainer.decode(_:default:)` in `Domain/SavedField.swift`); key names do not change, so the file and the server's JSON read as before. Saves and sends log their failure instead of dropping it, through `PLLog` (`Domain/PLLog.swift`): `Store.save()` logs an encode or write failure under category `store`, and the API client logs a request it could not send, refuse or decode under category `sync`, with the invite code and push token of a path hidden (paths and key names as public; never a song's words, a name or post text). Smaller saves log under `practice`, `account`, `notifications`, `listen` (chord timing, recording answers, listen links) and `share` (the share panel's and widget's files). Reads that fall back to a default on purpose (a missing cache, a refresh that is tried again) are left as `try?`. GRDB was the plan ([TECH-SPEC.md](TECH-SPEC.md) section 2); it is not used. |
| Who the phone holds | The folder `church-held` beside `church.json` | An empty file for each group on the phone and each person it holds them for (`Store/HeldMarks.swift`, TECH-SPEC section 6). Deleting one takes no free space, so whoever leaves is gone at the next launch even when `church.json` could not be saved without them. |
| Changes waiting to be sent | The outbox, inside the same store | Sent in order when online. |
| Session token | Keychain (`KeychainSessionStorage`) | Never in defaults or files. |
| Spotify tokens | Keychain, marked "this device only" | Nothing reaches the server. Erasing the phone removes them. |
| This Sunday, the share panel's list and reminder songs | App Group `group.com.rojcarranza.praiselineup`: `this-sunday.json`, `add-to.json`, `reminder-songs.json` | Written by the app, read by the widget, the share extension and the notification extension. Erasing the phone deletes them, and so does a group that leaves it (`AppGroupLists`, TECH-SPEC section 7); the app then writes them again from its store. |
| Diagnostics waiting to go | A folder in Application Support | Removed once the server answers 2xx, or 400, 404, 413 or 422. Any other answer keeps it for the next launch or sign-in. |
| Small settings | User defaults | Includes this phone's push token while a person is signed in, the server override `plServer` (a launch argument `-plServer` sets it for tests) and the owner flag per account. |

## Which server a build talks to

| Build | Server | Entitlements file | Invite links |
|---|---|---|---|
| Debug (Run from Xcode) | Test server `https://test.praiselineup.com` | `ios/PraiseLineup.entitlements` (`applinks:` the staging host) | Staging host |
| Release (TestFlight, App Store) | Live server `https://praiselineup.com` | `ios/PraiseLineup.Release.entitlements` (`applinks:` the prod host) | Prod host |
| Any build with `-plServer <url>` | That address | Unchanged | Unchanged |

The choice is made in `ios/PraiseLineup/Account/APIClient.swift` (`ServerConfig`).
Both hosts are Google Cloud Run services in `europe-west4` (Netherlands).

Issue [#314](https://github.com/rojcarranza/praiselineup/issues/314) moved the app to these custom names, with the invite-link hosts following.
The older `run.app` addresses keep serving app versions from before the switch.
Release must not ship before 13 December 2026, as #314 records.

## Sign-in

- **Sign in with Apple:** AuthenticationServices.
  The app sends Apple's identity token, a random nonce (Apple receives its SHA-256 hex) and the authorization code to `POST /auth/apple`.
  The server returns its own session token, which the app keeps in the Keychain.
  An answer asked with a sign-in the phone no longer holds is dropped (`APIClient`, `GroupScope`).
- **Google:** no Google SDK.
  The app opens Google's sign-in page in SwiftUI's web sign-in sheet (`https://accounts.google.com/o/oauth2/v2/auth`), scope `openid profile`, with PKCE (S256).
  Google returns to the iOS client's reversed id URL scheme, the app trades the code at `https://oauth2.googleapis.com/token`, then sends Google's ID token and the nonce to `POST /auth/google`.
  The server keeps no Google token and no email address.
- **Test sign-in** (`/auth/test`) exists only for automated tests in debug builds.
- The two sign-ins are separate accounts until linked in Settings.
  Details: [TECH-SPEC.md](TECH-SPEC.md) section 7.

## Sync

- A **light round** sends the queued changes, and the person's away dates and settings on the bundled starter songs when they changed here (`PUT me/away`, after `GET me/away` to join them with what another phone saved; `PUT me/starter-prefs/{id}`), then makes one `GET churches/{id}/changes?since=` call (without `since`, the whole group, until a round has ended once with an app that keeps removed songs).
  It runs every 30 seconds while the app is open, and 1.5 seconds after a change is queued.
  It also reads the church's licensed catalog right before it sends a key on a catalog song, and when the answer brings one, since the key counts from a name only the catalog has.
- A **full refresh** adds the members, the groups (with this person's role in each, the open one too), other groups' dates, starter songs, for a church its licensed catalog (`GET churches/{id}/catalog-songs`, [TECH-SPEC.md](TECH-SPEC.md) section 6; Library lists it only while the `licensed-catalog` switch is on), the team feed, blocks, away dates, once per group its whole date list (for the past dates of Home's Earlier list), once per church its whole event list (for events added before the phone knew events) and, for a leader, the reports and the unavailable list.
  It runs on launch, on return, on pull-to-refresh, on Sync now, on a push, on a group switch, and as the loop's round once 5 minutes have passed.
- While the owner **blocks the open group**, a round reads the list of groups and asks for nothing under that group; it still sends the other groups' changes and the person's away dates and starter-song settings, and a full one reads the away dates.
- **Profile photos** (PLS-569): the member list and the account carry `photoVersion`.
  After each member list `ProfilePhotos` downloads, without holding up sign-in or the sync round, a teammate's picture (`GET churches/{id}/members/{userID}/photo`) once per version into `Application Support/PraiseLineup/ProfilePhotos`, and `PLAvatar` draws it in place of initials (by account wherever the screen knows the member, so two members who share a name each show their own; by name only where it knows no account, and then only when one member of the open group has that name).
  A person's own photo is picked with the system photo picker, framed in a circle, cropped to a 512 x 512 JPEG of at most 150 KB with no metadata (`ProfilePhotoCrop`) and sent with `PUT /me/photo`; `DELETE /me/photo` removes it.
  Sign-out and account deletion erase the folder.
- Stage mode reads only the local store, so it never waits on the network.
- The server answers `426` when the app is older than its minimum version; the app then says "Update the app" and keeps the outbox.

Full rules: [TECH-SPEC.md](TECH-SPEC.md) section 6.

## Push

1. The app asks for notification permission when the person taps Turn on in Settings.
2. It sends its APNs token to `PUT /devices/{token}` with `environment` (`sandbox` in a debug build, `production` otherwise) and the list of muted kinds.
   It removes the token with `DELETE` on sign-out, and has the server end the sign-in only after that.
3. The backend sends a push for each kind the person has not muted.
   The push asks the app to fetch changes; a tap opens the right screen.
4. Day-before reminders arrive with a title and a count.
   The notification service extension adds the song titles from `reminder-songs.json`, so no song title goes through Apple.

## Diagnostics and analytics

- **Diagnostics:** MetricKit payloads are reduced to crash, hang, launch and disk-write data with the region removed, on a thread with a 16 MB stack so a deep call stack cannot overflow it, cut at 510 JSON levels so the server can read them, saved as files, and posted to `POST {server}/diagnostics` with no `Authorization` header.
  Only while a person is signed in, and in the background.
- **Analytics:** four signals (screen opened, practice started with its tool, group kind and days-to-next-date bucket, stage mode used, setlist published) posted to `https://nom.telemetrydeck.com/v2/`.
  No titles, text, names or ids.
  Sent only while signed in, and only when the app id is set in the build.
- **App privacy:** [app-store/privacy-label.md](app-store/privacy-label.md) and `ios/PraiseLineup/PrivacyInfo.xcprivacy` must agree.

## Apple frameworks and third-party code

Apple frameworks imported by the app and its extensions (from the source imports): SwiftUI, Observation, UIKit, Foundation, AVFoundation (audio and the metronome), AuthenticationServices, PDFKit, Vision, VisionKit, PencilKit (ink), MusicKit (Apple Music), StoreKit (Plus), EventKit (calendar), ActivityKit (Live Activity), WidgetKit, AppIntents (Shortcuts, Siri, Focus), UserNotifications, MetricKit, CryptoKit (nonce hash and anonymous id), Security (Keychain), Accelerate (pitch and key analysis), UniformTypeIdentifiers, PhotosUI, ImageIO, CoreGraphics, Compression, Network, os, Combine.

Third-party code:

| Code | Version or source | Where | Licence |
|---|---|---|---|
| Spotify iOS SDK (`ios-sdk`) | Exact version 5.0.1, Swift Package Manager, pinned in the project and `Package.resolved` | App target, `Listen/SpotifyPlayback.swift` | Spotify's terms |
| chords-db | MIT, from `@tombatossals/chords-db`; `ios/Tools/generate_chords.py` turns it into the bundled JSON and `ios/Tools/patch_chords.py` corrects and extends it from chords-db's master branch (commit `df06fa7`, October 2025) | `Packages/ChordDiagrams/` | MIT (`Sources/ChordDiagrams/chords-db-LICENSE.txt`, a package resource shipped in the app) |
| Figtree, Newsreader, JetBrains Mono | Static TTF files | `DesignSystem/Fonts/` | SIL Open Font License (texts bundled) |
| Songbook (starter songs) | Public-domain hymns, checked folk songs and CC BY 3.0 and CC BY 4.0 worship songs | Bundled data | See [VISION.md](../VISION.md) |

The app does not link ChordSheetJS or any other GPL code ([TECH-SPEC.md](TECH-SPEC.md) section 1, principle 5).

## Build and release shape

- Targets build from `ios/PraiseLineup.xcodeproj`, scheme `PraiseLineup`.
  Team `GS774V78F4`, automatic signing, iOS and iPadOS 27.0 minimum, marketing version as checked in (the version `main` builds toward; `ios/Tools/release.py bump` changes it) and a build number floor (the number checked in: `6.1` since 0.2.3, counted as 6; `upload` never commits a number) that `ios/Tools/release.py upload` replaces by stamping each upload's next whole number into a clean clone, so an upload's real number is its `vX.Y.Z-bN` tag; upload options in `ios/ExportOptions.plist` keep Xcode from changing it; never set by hand).
- Entitlements on the App ID and the app: Sign in with Apple, Push Notifications (`aps-environment`), App Groups, Associated Domains, and MusicKit (ticked on the App ID in Apple's portal, not in an entitlements file).
  Details and set-up: [SERVICES.md](SERVICES.md).
- Release steps: [RELEASE.md](RELEASE.md) and [RELEASING.md](RELEASING.md).
  Testing layers: [TECH-SPEC.md](TECH-SPEC.md) section 16.
- Every change reaches `main` through a pull request after Infinitary's own review and checks, with no no-mistakes gate ([AGENTS.md](../AGENTS.md)).
  GitHub runs no checks; its one workflow, `.github/workflows/close-batched-issues.yml`, closes the issues of changes Infinitary merges through a batch pull request, calling `gh-axi` at the version the workflow pins, never plain `gh`.

## The songs read model

Every list of songs, Library, Add from library, Build a setlist, Combine's picker and the song editor's tags, reads one object, `SongsReadModel` (`Store.library`), and asks it one question: `rows(in: scope, query:, tags:, order:)` answers the ids to draw and the one count of all that match (`SongRows`), so two lists that ask the same thing show the same number.
A scope is a library by its tab (`.library("All")`, a group, Mine, Catalog, Songbook), every listed song (`.listed(besides:)`), the songs a setlist can still take (`.setlist(besides:)`) or what one library holds of another scope (`.source(_:of:)`); the order is the tab's own, A to Z, recently added, or each library's songs together (`.source`).
Add from library, Combine's picker and the Setlist sheet of someone who plays alone draw one view, `SongPickerList` (`Screens/Library/SongPickerList.swift`): the search, a button for each library that `sources(in:)` finds in the sheet's scope, the tags and the songs, which narrow together.
A sheet offers no song of a group other than the open one, and each song it offers stands under exactly one button; `SongSourcesTests` runs every arrangement of a small library against both rules.
The one search rule is `SongSearch` (`Domain/SongSearch.swift`): title and artist, with case folded and an accent counted as one character or two (an accent or punctuation mark is not dropped), a one or two letter query also a key.
The model holds the listed rows, a lookup by id, each library's rows, the A-to-Z order, the search text, each song's tags and the set of songs a person may remove, and it answers from them; a screen does no filtering, sorting or splitting of its own.
`SongsModelBuild.parts` makes the model's contents from a copy of the store's state alone (`Store/SongsModelBuild.swift`), so after a write to the songs, the groups or the practice area `Store.buildLibraryAhead` makes them on another thread and installs them when the revision still stands, then warms the search index; each write cancels the build its turn queued before, so one turn makes one build.
A model carries what the one before it worked out (folded search text, letters, A-to-Z place) for each song whose title and writers did not change (`SongsReadModel.Carry`), so a read that comes before that build finishes builds the rows on the main thread but folds and sorts only the songs that changed.
A model built either way answers alike (`SongsReadModelTests`).
`Song.chart` parses the chart once and keeps it with the song (`ParsedChart`, not saved: `church.json` is unchanged) and `Store.songs` reads the model's rows, so neither parses a chart or filters the songs on a read (the first read after a write builds the model's rows, as above).
`PLList` (`DesignSystem/Components/Lists.swift`) draws every list that grows with the church, always lazily, from items; `ios/Tools/check_lazy_lists.py` (run by hand) fails a `ForEach` over a store collection, or over a local set from one, anywhere else.
The store's two dates a group (`earlierDates(perGroup:)`) is not such a collection.
`SongsSpeedTests` holds a letter in Library, a letter in Add from library, a letter right after a write, one song write with the redraw that follows it and a second read of every chart at 5,000 songs to budgets written in the test (a Debug simulator build runs several times slower than the 0.15 s a letter that `docs/TECH-SPEC.md` section 16 sets for Release).

## A new player's first songs (PLS-923)

With no feature switch (PLS-1074: every new Just me start; a new signed-in account follows once the server stops starting it with the Songbook on, PLS-1077), a new Just me start leaves the Songbook switch off, and an install whose switch is already set keeps it.
The person picks Songbook songs in `SongbookPickerSheet`, and `SavedState.songbookPicks` keeps them on the device as Songbook ids in the order picked, never copies, so a correction to a Songbook song reaches them; `listedSongs` lists a Songbook song while it is picked, and Start over erases the picks.
While the Songbook switch is off, `SongsReadModel` still lists every Songbook song under the Songbook tab, browse-only: they stay out of All and every other list until picked.
A leader picking for a group adds each song as the group's own copy (`copySongbookSongs`, through `addGroupCopy`), sent to the server like any other group song.
Nothing new goes to the server for a person's own picks.

## A song's order as a guide (PLS-750)

For everyone since 0.6.0 (the `song-order` switch is gone), the song page and stage mode show `SongOrderStrip` under the song's title.
The order is `SongOrder.shown`: the chart's play order (`{x_order}`, `ChordProSong.order`) while it fits the chart (`fitting`), else `SongOrder.written`, the sections as the chart writes them with each repeat as many times as its count says.
While a recording times the song, the song page reads the order from the timed chart (`timedChart`), the one the click and the chord light play, so the line and the click agree.
It is the same order the timeline plays, so the click, the band backing and the chord light follow what the strip shows.
`SongOrderSheet` edits a `SongOrderDraft` (each place keeps its id through moves, and only a section played more than once can lose a place), and `Store.saveSongOrder` writes the order into the chart's text with `ChordPro.settingOrder` through `saveEdited`, as Edit as text saves a chart: a version of the song, sent to the server like any chart edit.
The written order takes the line out again.
A chart whose sections cannot all be named once (`ChordTiming.isOrderable`), an order that no longer fits the song as it is now, or a save over an order or sections that changed since the sheet opened, is refused.
`DisplaySettings.showSongOrder` (on by default, kept on the device, erased by Start over) hides the strip on every song.
Nothing new goes to the server: the order rides in the chart's text.

## A song's progress mark (PLS-975)

For everyone since 0.6.0 (the `song-progress` switch is gone), each song carries the person's own mark, `SongPrefs.progress` (Learning, Can play or By heart).
It is a person-set value like capo, not a state machine: the person's tap sets it through `Store.setProgress`, and nothing else writes it.
It travels with the person's other song preferences as `progress` on the prefs body ("" is a cleared mark; a server that leaves the field out keeps the device's mark).
A save changes the mark only when the person picked it on that phone and the server has not answered yet (`SongPrefs.unsent`), so a phone that has not read a newer mark never lowers it.
Every other setting the server keeps goes the same way (`SongPrefs.KeptSetting`): a save names the ones changed on that phone, and the server writes only those ([TECH-SPEC.md](TECH-SPEC.md) section 6).
A pick made while a save is on its way stays unsent, and a pick the server refused is not sent again.
The last pick to reach the server wins, so a pick made offline can replace a later one from another phone.
`Store.setReady` offers Can play (`SongPrefs.canPlayOffer`, kept on the device only) while the song is unmarked or Learning, and `SongPrefs.ladderReached` does the same for the tempo ladder; `shownOffer` hides an offer below the mark.
`SongProgressRow` draws the marks, the offer and the practice tempo against the song's at the end of the chart, above Mark ready; `SongChartPane` measures its height, with Mark ready, from a hidden copy of the footer, and the fit keeps that room free.
`PLSongRow` shows the mark as `PLProgressBadge` from a `PLProgressLabel`, so the design system, which the share extension also builds, needs no app type.

## Unsaved work

`Drafts` (`Domain`) holds what a person typed or picked and has not saved: one draft for each song, date, event, post, note or form (`DraftKey`), with the group a save goes to.
It is made once for the app, so no page owns the words: a page shows its draft, and closing it, for whatever reason, loses nothing.
A draft goes when it is saved or discarded (`Draft.done`), and all of them go with the person (`Drafts.clear`): their own sign-out, Start over, or another person's sign-in.
A sign-in the server ended keeps them for the same person.
They are in memory only, so they do not outlive the app's process.

- A page of the Library, Combine songs, an import review and the text editor take their draft with `showsDraft`, which also has `LeaveGate` ask before the person leaves it with unsaved words on screen; `keepsDraft` does the same without a question.
- A form opens with `plForm`, which has the app's root show it (`FormHost`), so it stays up when the page under it goes.
  When its group, date, event or person is gone, or the sign-in it was opened with, it says so over the locked Save, and closing it asks when the words would have nowhere to go back to.
- Inside either, `@Drafted` keeps a value in the draft and says it is unsaved while it differs from what the page opened with.
- `Drafts.follow` ties them to the store and the account, and asks about the songs' drafts once the server ends the sign-in (`SaveQuestion`).

`OpenWorkTableTests` meets every page that holds unsaved work with every group and sign-in change, and checks that no sheet then names or lists another group's people.

## The song page's views

`SongScreen` keeps only what its children share (the page's `SongPageModel`, the song it shows and the sheet that is up) and builds them in `content`.
`SongChartPane` draws the chart and header and owns how the chart is laid out and scrolled; `SongControlsLayer` owns the heights of the Listen strip, dock and click's bar around it; `SongToolbar` owns the delete and clear-drawing questions; `SongEditHost` owns Edit chart's way out and the text editor, and `RootView` shows the question whether to save (`SaveQuestion`), which outlives the page; `SongPageSheets` shows the sheets; `SongPageHooks` times the song, lights the chord the click is on, reads the recording's parts and keeps the follow, band and loop in step.
Each of them holds the rest of its own state as `private @State`.
`SongPageModel` keeps the page's machines, each one value written only from the model: `ChartFollow` through `send(_:)` and `PracticeLoop` through `handle(_:)`.
The Edit chart session is in the app's draft of the song ("Unsaved work") and is written by `beginEdit`, `endEdit`, `save(in:)` and `withEdit(_:)`, and what each move does is decided inside `ChartEditSession` (`send`, `setSide` and its save rule).
`SongClick` carries out what the click, the band and the loop ask for, and `SongContext` reads the song as this person sees it; both are built again on each draw and keep nothing.

## Looping a section and the tempo ladder (PLS-751)

For everyone since 0.6.0 (the `practice-loop` switch is gone), a tap on a section's tag while the song page's click plays offers Loop (`LoopOffer`), and the loop's panel (`LoopPanel`, with `LadderSheet` for the ladder's start and step) floats over the chart on the dock's side.
The offer and the panel share the floating stack with the click's bar, which `hideBarLater` hides 3 s after the count-in or the last touch, so anything above the bar drops by its height when it goes.
`SongClick.sectionTapped` therefore sets `barShown` to false as an offer appears, and `SongClick.hideBarLater` keeps a bar brought back over an offer until the offer goes; a drummer's panel opens over the offer instead and folds on time (issue #1038).
`PracticeLoop` is the state machine (off, offered, looping with an optional ladder): `handle` is its only move and returns effects that `SongClick.apply` carries out.
Looping sets `MetronomeEngine.loop(_:)` to the section's song beats (`ChordTimeline.sectionBeats`): the engine resumes at the section's first beat once, then `ClickPlayer` wraps the band's ticks inside `loopTicks` as it schedules them, so every later pass follows with no gap, and `songBeat` wraps the light the same way.
`MetronomeEngine.loopPasses(for:)` counts the passes played from the audio clock; the page reads it and tells the machine each one.
The ladder's start goes through `setPractice`, and each climb at the end of a pass through `SongPrefs.ladderReached`, which offers Can play when it reaches the target: either way it is the song's personal practice tempo and never the team's.
Pressing Loop and turning the ladder on each return a `count` effect, which the page sends as the anonymous practice-started signal with the tool `loop` or `ladder` (`Store.countPracticeStart`); a pass, Again or a move to another section counts nothing.
Ending the loop resumes the song at the next bar after the beat playing; starting or stopping the click, another song or leaving the page end it, and stage mode has no loop.
Nothing new is kept: the practice tempo is the one the song page already keeps, and the only thing sent is that anonymous count.

## Library, libraries first (PLS-765)

For everyone since 0.6.0 (the `library-home` switch and the flat Library are gone), `LibraryScreen` shows `LibraryHomeView` (one search across every library, the libraries, the Recently opened shelf) or `LibraryListView` (one library: its own search, A to Z or Recently added, tags).
`Store.libraryEntries` lists the libraries from `SongsReadModel`'s tabs (each group, Mine, Catalog, Songbook).
Where Library was left is `LibraryNav`, shared by the phone and the iPad, where the sidebar lists only sections and groups; `RecentlyOpened` keeps the shelf's chart ids on the device in user defaults, and forgets them when the phone is erased.
Nothing new is stored on the server or synced except the song's `createdAt`, read when the server sends it.

## Rules to prove

Each rule is a sentence from the PRD (section 6.6) or `AGENTS.md`.
R1 to R15 are about something a TLA+ spec in [state-machines](state-machines/specs.md) or `proofs/tla/` models.
R24 has its own spec, `proofs/tla/ChordTimingStays.tla`.
R17 and R33 have Lean proofs, `proofs/Rules/R17.lean` and `R33.lean`.
R6 is checked on the spec `proofs/tla/SetlistSongChange.tla`, which adds a change of the song itself to `proofs/tla/SetlistSync.tla`.
`proofs/tla/KeyNameCorrection.tla` states what a corrected key name does to a planned date (PRD 6.1 D), the one change of a song that dates follow, and `proofs/tla/CatalogKeyName.tla` the same for a licensed catalog song.
R19, R21, R23 and R27 have Lean proofs, `proofs/Rules/R19.lean`, `proofs/Rules/R21.lean`, `proofs/Rules/R23.lean` and `proofs/Rules/R27.lean`.
R31 has a Lean proof, `proofs/Rules/R31.lean`.
R2, R3 and R5 are checked on the spec `proofs/tla/SongSync.tla`, R4 on `proofs/tla/SetlistSync.tla`, R10 on `proofs/tla/PushRegistration.tla`, and R28 and R29 on `proofs/tla/DatesAndFeed.tla`.
R9 and R11 are checked on the spec `proofs/tla/SessionGroups.tla`.
R30 has its own spec, `proofs/tla/OwnSongsStay.tla`.
R7 and R8 are checked on the spec `proofs/tla/FollowTheLeader.tla`.
R12 is checked on the spec `proofs/tla/SoundSession.tla`.
R15 is checked on the spec `proofs/tla/TaskSimulators.tla`.
R16 is checked on the spec `proofs/tla/GroupContent.tla`.
R25 is checked on the spec `proofs/tla/StageOffline.tla`.
R26 is checked on the spec `proofs/tla/StageQuiet.tla`.
R32 has a Lean proof, `proofs/Rules/R32.lean`.
R18 has its Lean proof, `proofs/Rules/R18.lean`, whose opening comment names what it leaves out.
R20 has its own spec, `proofs/tla/ProgressMark.tla`.
The others have no spec or proof yet, and each one's piece writes it: a TLA+ spec where the rule turns on the order of events, a Lean proof where it must hold for every input.
PRD rule 10 rests on two specs, so it is listed as two rules.
PRD rule 23 is listed as four: songs, setlists, dates with church events, and the feed.
`Covers` names the code whose change could break the rule.
The rules `scripts/proofs.sh` holds are those whose piece is marked done in the [build plan](BUILD-PLAN.md).
For the others, `ios/Tools/check_specs.py` runs the specs there are, which check the design, and that check is not tied to the shipped code.
So a change to a file under `Covers` waits for the piece of each rule that covers it.
R13 and R14 share one spec, `proofs/tla/AddSongIntake.tla`, and the program `AddSongReplay` in `proofs/cases/app/` plays its orders on the app's own `Import` folder, built for the Mac.
That replay does not reach the screens' own code: that `ImportReviewScreen`, `SongEditorScreen` and `CombineScreen` save only from their Save button, and that `ImportRunOverlay` hands the run its library, is read, not checked.
R14's replay plays a named set of sheets, not every sheet: what the reader is known to miss is in [TECH-SPEC.md](TECH-SPEC.md), section 15.
`proofs/cases/R14.sh` then runs the program `SongFileCases`: every form of song (`SongForms`), each as a ChordPro file, chords above words, a Word file, an RTF file and a PDF, whole and cut short at points drawn from a fixed seed.
A whole file has to read as the song it was made from, and one cut short is refused or keeps every word and chord left in it.
A PDF prints some of the subtitles as a line under the writers that no name explains, and that line has to be the song's subtitle.
These files are plain ones the check writes itself, so it does not reach what other programs put around a song: columns, tables, fonts and pictures.
`proofs/cases/app/` builds the app's own files for the Mac once, through links, and each rule that needs them adds a program of its own there.
A file the linked folders gain is built with them, so a new type it takes from a screen needs a stand-in in `proofs/cases/app/Sources/PraiseLineup/StandIns.swift`.
`proofs/cases/app/build.sh` builds it, and in Claude Code's sandbox on a Mac it builds without Swift's own sandbox, since macOS starts none inside another.
The command it prints starts the program through `proofs/cases/app/settings-in-memory.sh`, which keeps it from macOS's settings agent and from `~/Library/Preferences`, so what a pretend phone saves stays in the program's memory and leaves no file on the person's Mac; `ios/Tools/package_tests.py` starts the packages' tests through it as well.
That sandbox also has to let commands write to the temporary folder macOS gives each person, which Swift's build and the app's saves use there; until it does, the check says so and names the folder ([SETUP-FROM-ZERO.md](SETUP-FROM-ZERO.md), section 5).
`settings-in-memory.sh` also keeps the person's Contacts out of reach, since macOS itself reaches for them some two seconds into a `swift test` run that holds the app's code, whatever the test does.
So a `swift test` run by hand goes through it too: `sh proofs/cases/app/settings-in-memory.sh swift test --disable-sandbox`.
In a session that is in a sandbox already, macOS refuses this one, so the program starts without it: whether its settings and Contacts are held back is then up to the session's sandbox, and `settings-in-memory.sh` says so when that one lets settings through.
`ios/Tools/no_simulator_tests.sh` needs no such block: its hidden apps did not reach for Contacts in a run of every unit test (1 January 2027).
The push check judges each commit in a new checkout, so `proofs/cases/app/build.sh` copies the sources by content into a folder kept on the computer and builds there, and Swift rebuilds only what changed.
One build makes every program, and while the copy holds what was built, a later script takes its program without asking Swift, which would make it wait its turn.
A rule's script builds through `run.sh` or `build.sh`, never with `swift build` itself.
The first folder is `PL_PROOF_BUILD`, else `~/.cache/praiselineup/proof-build`, and up to two more stand beside it with `-2` and `-3` at the end, about 1.3 GB each, so checks of different branches at the same time do not build over each other.
`proofs/cases/app/folder.py` gives each check a folder of its own until its `scripts/proofs.sh` ends or is killed: a free one with the fewest files to change, else a new one, and a check that finds all three in use builds in its checkout to its end.
[`ProofBuilds`](state-machines/ProofBuilds.tla) is the spec of that; run it with `python3 ios/Tools/check_specs.py ProofBuilds` after a change to `folder.py` or to how `build.sh` locks a folder.
A new folder, another toolchain or SDK, a folder it may not write or a set `NEW_PROJECT_FRESH` builds from nothing, and so does a kept build that fails: the build of the checkout then judges the code.
`scripts/proofs.sh` checks several rules at once, so two rules' cases may not use the same port, file or folder at the same time.
A Lean proof or spec that passed is saved in the check's tools folder (`NEW_PROJECT_TOOLS`, else `~/.cache/new-project`) and reused while the files it reads, the tools, their settings and the script are unchanged, in the same clone; one whose inputs the script cannot list runs every time, as do all replays and cases.
So no file in `proofs/Rules` holds a program or the word import outside an import line, which `scripts/test_proof_reuse.py` checks.
`--fresh`, or a set `CI`, reuses no saved proof.
The whole proof check runs from nothing before every release ([RELEASE.md](RELEASE.md)).
`python3 proofs/cases/app/test_build.py` checks the copy and the folders; run it after a change to a script there.
R24's spec plays every order of timings, edits, saves and syncs of two phones, up to two timings on each phone and two edits in all, and `proofs/cases/R24.sh` ties it to the app: it builds the app's own timer, song page reading, store and sync for the Mac through the links in `proofs/cases/app/`, and plays the order that breaks the rule and its neighbours on two phones with a pretend server.
The replay does not reach the lines of `SongPageHooks`, `SongPageSheets` and `SongChartPane` that call the timer and the store, which it repeats, or the server's own code.
R30's spec plays every order of picking where a song goes, saving and deleting it, and up to five moves: a group left, a group joined, the server ending the sign-in, the person signing in again; with two groups the person leads and two songs.
`proofs/cases/R30.sh` ties it to the app: the program `R30Replay` in `proofs/cases/app/` makes a new song in the song editor, in an import up to its review or in Combine songs, for Mine or for a group, or takes one the share panel saved to Mine.
It leaves both groups in every order around that song's save, and holds the rule after every step.
For every new song the orders put an ended sign-in among those steps, with the save before, during or after it; for every one but the shared song, also a switch of group, a sync or a relaunch.
Only a song made in the song editor for Mine is also edited, copied to a group, or deleted, the delete beside a shared song that stays.
It runs the app's own import run, file reader, share hand-over, store, sign-in and sync, and a pretend server answers.
It repeats the lines of the Library, song editor, import review and Combine songs screens that call them, so it does not reach those screens' own lines, the reading of a picture or a PDF, or the share panel; joining a group again and a leader taking the person out are played for a song from the song editor or the share panel, not for one from an import or Combine songs.
`GroupsTests` and `SharedSongsTests` hold the pick the library and the share panel pass on.
R21's proof is of a design of one song on one date, where a change to the date's key or tempo, or to the song's tempo or chart, reaches every phone before the next one is made, and `proofs/cases/R21.sh` ties it to the app: it builds the app's own store, sync, stage and chart files through the same links, plays the cases in `proofs/cases/R21.txt` on a leader's and a member's phone, and compares what both show and send.
Those cases do not reach the server's own code, which a pretend server stands in for, or the lines of a screen that call the store, which they repeat.
They follow a leader's page turn only as far as the server, so neither the proof nor the cases cover the page a teammate's stage mode then shows.
The proof covers what the team's chords are called as well as how they sound: a chord a leader picks while reading in another key reaches the chart as the song's own key names it, such as D/F♯ in a song in G.
A chord they want under another name, such as D/G♭ there, keeps its sound and can come back as D/F♯, since their chart shows both alike.
The proof leaves out a leader's page turn, which sends the page of their own layout, as leading is meant to.
It does not cover a drawing a leader shares, which carries the leader's own key, capo and lyrics view and shows to teammates only in that view: the team is meant to see it in the key it was drawn in (PRD 6.1).
R22's proof is of a design of one phone that people take turns on, and of the signals it sends to the counting service.
For every order of sign-ins, sign-outs, erases and counts, a signal is sent only while a person is signed in, holds only words from a fixed list and counts under a number the phone drew at random; and the same history with other names, songs, posts and notes, or other people of the same groups, sends the very same signals.
The next person who signs in on that phone counts under the same number, until the phone is erased.
`proofs/cases/R22.sh` ties it to the app: the program `R22Cases` in `proofs/cases/app/` plays the cases in `proofs/cases/R22.txt` on the app's own sign-in, store, sync and analytics code, with a pretend server that fills the phone with names, songs and posts.
A stand-in for the counting service reads each request the app sends it, address and headers included, and anything in one that the design does not name makes the answers differ.
The program repeats the lines of `RootView` that tell the analytics code of a sign-in or sign-out and of an open tab, the line of `DeviceErase` that forgets the number, and the lines of screens that count.
So a change to `RootView` that stopped telling it of a sign-out would pass this check.
The cases also do not reach the moment between the end of a sign-in and the screen's next update, when the analytics code still takes the person as signed in, or a signal already on its way then.
Nor do they reach deleting an account, the app closed and opened again, the release build's service address and app id, a sender with a connection of its own, what the service can tell from the connection or a cookie it sets, crash reports, or what the server counts.
R23's proof is of a design of everything the app keeps on the device for a Just me player, and of the lookups and sign-ins whose answers are still on their way: for any order of what they did before Start over, nothing of theirs is kept after it, whichever answers, returns to the app and restarts follow.
One thing stays, and only while the app has no Calendar access: which calendar entries it wrote, so it can remove them once access is back.
`proofs/cases/R23.sh` ties it to the app: the program `R23Cases` in `proofs/cases/app/` plays the cases in `proofs/cases/R23.txt` on the app's own store, settings, lookups and erase code, one pretend phone a case, and lists everything left in its settings, its folders, the lists it writes for the widget and the share panel, and the web answers it kept.
The web, the calendar, the Keychain and the recording players are stand-ins there.
In some cases the phone is full: its folders refuse those lists when the app writes them again, so only the erase's own deletes remove the old ones.
A field of the store that holds anything after Start over makes the answers differ, whether or not a case put something there.
`proofs/cases/R23.sh` also runs the orders of `NothingLeftReplay` that erase the phone, described with R9 below.
Each step waits until every lookup is over or waits for the web, however long that takes, and the stand-in for the web is slow on purpose, so a busy computer gives the same answers as an idle one.
The cases do not reach the lines of `AppDependencies` that hand the erase its parts, which `LeavingThePhoneTests` runs, what Apple's and Spotify's own code keeps, whether a full phone also refuses to save the settings, the song names kept for the day-before reminder, which a Just me player has none of, when iOS draws the widget again, or a song opened from another app that still waits for its review.
R31's proof is of a design of one song and its credits (`proofs/Rules/R31/Design.lean`): a file or sheet taken in, a save and the read of the server's answer, the song editor and its Save as a new song, an older version put back, and two songs combined.
`proofs/cases/R31.sh` runs the cases in `proofs/cases/R31.txt` through the app's own functions for those, in the same Mac build.
Before them it saves, moves to every key and reads back every form of song (`SongRoundTrip` in the `Domain` package's `SongForms` target), and fails on the first header line, chord, note, mark, drawing or credit that changed.
R31's cases do not reach how a PDF, a picture or a web page is read into lines, the server's own code, how two lines joined into one look, or one song combined with itself, whose artist the app names once and the design twice.
R31's proof leaves three printed lines out of the song's credits: the church's own licence, the words "Copyright not stated", and what a song was combined from.
A chart with two `{ccli}` lines keeps the last, and one that says more than a number keeps its first run of digits.
R2 and R5 hold in the spec for every order of two leaders' phones, two edits, one lost answer and a deletion, but without a leader removing a song: the spec's `SongSync-planned-removal*` runs cover that, by hand with `ios/Tools/check_specs.py`, and the replay plays removals on the app on each push.
`proofs/cases/R2.sh` and `R5.sh` tie them to the app: the program `SongSyncCases` in `proofs/cases/app/` plays the order that breaks each rule in the spec, and other orders like it, on two phones, and holds the rule after every step.
It makes the calls the screens make, and a pretend server answers.
Four of R2's orders give the leader a second group and make two songs of one sheet on one phone, imported, shared or typed, for one group, for the two groups or for a group and Mine; the spec has one group, so only the replay holds the rule there.
Eight more end the leader's sign-in while a page of the song or its editor is open and save from it before the same person signs in again; to the spec that phone is one with no network, so only the replay holds that the save goes to the hidden group.
That server lists a deleted song, marked as deleted, also when a phone reads the whole group again, as the real one does; R5 rests on it.
The song it holds names its credits in its chart, as the app saves it; a song saved before the app did so gets those lines on the phone at once, and on the server with its next save.
R3 holds in the same spec within the same limits: `SongSync-planned-removal` covers its half about songs when a leader removes one.
The last save is the one that reached the server last for the first time.
A phone whose save lost its answer sends that same request again under the key it had (`X-Save-Key`, [TECH-SPEC.md](TECH-SPEC.md) section 6), and a server that knows the key changes nothing, so a teammate's save in between stays.
It keeps the key while its leader is out of the group too: to the spec that phone is one with no network, so only the replays hold it, on the orders listed in `proofs/cases/app/random-orders.txt` for a date, its setlist, who has a part on it, a song's tempo and key and an event, and in `proofs/cases/R4.txt` for a publish and the sets.
A server that does not read the key takes the repeat as a new save, and then the older words come back; whether the real server reads it is not verified here.
`proofs/cases/R3.sh` ties it to the app through `SongSyncCases`: it plays the song editor, Edit chart, Song order, the song page's Save for team and "your version or theirs" against a teammate's change to a song, Edit chart against a teammate's removal of it, and two leaders' saves of one date, setlist and event, of who has a part on the date and of the group's roles, also with a lost answer.
It does not compare a song's artist, credits or place in the library, which `SongEditorOpeningTests` covers for the two editors, or play a group's name, its members' roles or the real server's code.
The broken setup breaks the rule's half about songs; `SongSync-broken-page-refused` and `SongSync-broken-page-saved-twice`, a server that takes a repeat as a new save, break the half about pages, by hand with `ios/Tools/check_specs.py`.
R12 holds in the spec for every order of a page shown or left, the app behind another one or back, the answer to the microphone question, calls, Hear the note, also during a call, the sound of a finished string, and the click, within the bounds in `proofs/tla/R12.cfg`.
That sound plays only while the tuner listens, which the spec states as `ChimeFits` and the replay checks after every step.
`proofs/cases/R12.sh` ties it to the app: the program `SoundReplay` in `proofs/cases/app/` plays the orders that broke the rule, others like them and every short order after a few of them on the app's own tuner and sound session, and holds the rule after every step.
A tuner that never listened again would keep R12, so the program also holds the spec's `TunerComesBack` after every order: a tuner a call stopped listens again once the call ends, if its page still shows.
A stand-in takes the place of the microphone and of the permission question, so nothing is recorded, and the program sends the notices iOS sends for a call.
It repeats what the Tools page tells the tuner; `ToolsTunerPageTests` checks the page itself, with a stand-in for stage mode, which it covers and announces as `RootView` does.
A sheet over the page, such as the tuner's own list of tunings, counts as the page showing, and so does an app that is inactive but still on screen.
Neither reaches a real microphone or a real phone call.
R15 holds in the spec for every order of three commands of two apps, one task each: runs with and without sizes, runs put inside the Mac's line by hand, also by an older copy of the script, `up`, `down`, simulators that wait too long or are shut down while a run waits for processors and memory, and boots that fail any number of times.
That a task takes no second place while another task waits is not part of R15: the spec's `TaskSimulators-rules-two-devices*` runs check it, by hand with `ios/Tools/check_specs.py`, and `ios/Tools/test_one_place_per_task.py` plays it on the script.
That a command never waits for a simulator while it holds the Mac's memory, put inside that line by hand or started for a task's second simulator by a run that holds it, is not part of R15 either: the spec's `TaskSimulators-rules-sizes*` and `TaskSimulators-rules-nested*` runs check it by hand, and `ios/Tools/test_booted_simulators.py` and the same test file play it.
A command that is stopped in the line and takes its place back is not in `proofs/tla/R15.cfg`: the spec's `TaskSimulators-rules-stops*` runs check R15 with it, by hand, and one of the orders played on the script has it.
`proofs/cases/R15.sh` ties it to the script: it plays the order that breaks the rule and others like it on the shipped `ios/Tools/task_simulator.sh` and an app's copy of it, and counts the running simulators after every boot.
Stand-ins take the place of `simctl`, `ps`, `xcodebuild` and the Mac's line, so no real simulator boots.
Neither covers a simulator booted outside the script, a copy of the script older than the shared limit, or the simulators of the full run and `gate_unit_tests.sh`, which the limit leaves out.
R4 holds in the spec for every order of two leaders' phones, one change to the songs, one to the script note and one to the sets, with their publishes and pulls; the spec's other runs add a lost answer, a tempo, a key and a member's phone, by hand with `ios/Tools/check_specs.py`.
`proofs/cases/R4.sh` ties it to the app: the program `SetlistCases` in `proofs/cases/app/` plays the orders in `proofs/cases/R4.txt` on the app's own store and sync, on two leaders' phones and a member's, and compares what the team reads at the end, and the badges a line names, with what the rule says.
It makes the calls the screens make, and a pretend server answers, which holds a leader's edit back from the team as [TECH-SPEC.md](TECH-SPEC.md) section 6 says the real one does.
So it does not reach the real server's code, where the rule has the gap PRD rule 22 names, or a publish the server refuses for good.
Its orders with a song another leader has just removed, with a refused save and with a lost answer also hold PRD rule 21, that the last save of a setlist wins, and that no publish goes on over a refused edit.
A publish sent again after a lost answer is the one that went before, so an edit made since waits for a publish of its own, also when the leader was out of the group in between.
Every order of those, for two leaders and up to three changes to the songs, is in the spec `proofs/tla/SetlistRefused.tla`, by hand with `ios/Tools/check_specs.py`; `SyncLiveTests.testALeadersChangesReachTheServerAfterAnotherLeaderRemovedWhatTheyName` asks the real server.
R20's spec plays every order of picks, other changes, saves, lost answers, refusals and pulls of a person's two phones, up to three picks, two other changes and one lost or refused save, and `proofs/cases/R20.sh` ties it to the app: it plays the orders that broke the rule, then every order of two picks, one other change and one lost or refused save, on the app's own store, built through the same links.
The same spec holds `SettingsKept`, that changing one setting of a song never changes another one the person set on another phone, and the replay checks it for the capo beside the mark; `NewerSettingsStayTests` does for each setting.
R20's replay does not reach `SyncEngine`, whose calls to the store it repeats and which `NewerSettingsStayTests` runs, or the server's own code.
Both also have one of the two phones signed out, or in Just me, while a mark is picked on a starter song: the mark waits for the person whose settings the phone holds, or with nobody known for the first who signs in, so the first pull after sign-in does not replace it with an older one.
R6 holds in the spec for every order of a leader's and a member's phone, one setlist edit, a tempo and a key saved for the date, one Ready and one change of the song's own key and tempo, and so does the rule that no phone, and not the server, gives a planned date the song's new ones.
A lost answer and a second leader (with a tempo saved for the date and no key) are in the spec's `SetlistSongChange-planned*` runs, by hand with `ios/Tools/check_specs.py`.
`proofs/cases/R6.sh` ties it to the app: the program `SetlistCases` in `proofs/cases/app/` plays the orders in `proofs/cases/R6.txt` on two leaders' phones and a member's, with a pretend server, and compares what the date then says with what the leaders saved for it, and what each phone shows with what the server holds for that person.
Among them are the order that breaks the rule in the spec, the same for a key and for a time signature, keys named with ♭ or ♯, and phones that still hold a date as an older app kept it.
The pretend server keeps a date's key, tempo and time signature when the song changes, as the real one's code does; R6 rests on it.
The full run asks the real one, in `SyncLiveTests.testADateKeepsItsPlanOnTheServerAndEveryPhoneAfterItsSongChanges`.
The orders with `keyname` correct the name of the song's key, and compare the chords the date then plays as well as its key.
`KeyNameCorrection` holds that for two leaders' phones and a member's, one or two corrections, a lost answer, a change of the date's setlist or its key, a change of the chords, and a teammate's save that asks whose version to keep, also where a phone reads the group while another one is open.
It does not hold while a correction is on its way: the song and each date's key are separate saves, so between the two, a leader's phone that reads and then changes the date's setlist sends the key by its old name (the run `KeyNameCorrection-today-read-between`).
Nor does it hold when the corrected song's own save loses its answer and the date's setlist is changed before that save goes again.
A date's key that lost its answer goes again by the name it had, and the corrected key follows it (`KeyNameCorrection-planned-closed-lost`; `KeyNameCorrection-broken-again-stays` is an app that leaves it).
`CatalogKeyName` states the same for a song of the licensed catalog, whose name only the owner corrects, and where the server moves every date's key and every person's own key in the same save.
It holds for two phones, up to two corrections, up to two picked keys and one setlist change at any moment, and in a run of its own a lost answer.
It rests on each sent key naming the version of the song it counts from, which the server moves by every correction since (`songVersion`); a key an older app sends names none, and the server keeps it as sent.
The orders in `R6.txt` that start with `catalog` tie it to the app, for a date's key and a person's own.
The full run asks the real server, in `SyncLiveTests.testACatalogKeyOnItsWayThroughACorrectionKeepsItsChordsOnTheServer`.
The spec leaves out the group's whole date list and a group that is not open, which those orders play too.
A leader whose app is older still sends a setlist's song without the values that were the song's own when that phone read it, and the server fills in the song's new ones, so a date is sure to keep its plan only once every leader has updated and synced once.
The replay makes the calls the screens make, and does not reach the screens' own lines or the real server's code.
R19's proof is of a design of one group's people, phones and server, where a phone lets go of the last person's practice when another signs in, and it compares every history with the same one without a person's practice: nobody else can tell the two apart.
A tempo a person gives with Save for team is theirs to give, so it counts as the team's.
`proofs/cases/R19.sh` ties it to the app: the program `R19Cases` in `proofs/cases/app/` plays the cases in `proofs/cases/R19.txt` on the app's own store, sign-in, sync and practice log, with a pretend server that writes down every word sent to the group, and compares what each phone shows and what was sent with the design's answers.
Some cases change a mark or a practice tempo on a phone that has not read the other one, changed on that person's other phone, and both stay.
In the cases nothing the app sends the group carries a mark, a practice day or a practice tempo that nobody saved for the team, and a phone that goes from one person to another, after Sign out with the songs kept or once the server ended the sign-in, shows the next person none of the last one's.
The cases do not reach the real server's code, the lines of a screen that call the store, which they repeat, marks on a person's own songs, which Sign out keeps on the phone, practice days left by somebody who signed out before the app noted whose they are, which go to the next person who signs in, or what the phone sends to be counted, which is R22's.
R9 and R11 hold in the spec for every order of two sign-ins, one join, one leave and one removal by a leader, and what a person made of a group's songs, such as their saved versions and settings, has to leave with the songs.
A person's settings for the starter songs are no group's: they stay on the phone when that person signs out, and leave when somebody else signs in.
The Songbook switch does the same, sent or not, and `docs/state-machines/SongbookSwitch.tla` holds its own rules: a choice reaches the account of the person who made it and nobody else's.
`proofs/cases/R9.sh` and `R11.sh` tie both rules to the app: the program `SessionGroupsReplay` in `proofs/cases/app/` runs the app's own store, sign-in and sync, with a pretend server.
It holds back each request of a sync, a refresh, a reopening, a join, a leave and a change of the open group in turn, ends the sign-in, and lets the answer come before or after the next person signs in.
After each step it reads the files of the store's folder and what the screens would show.
The first person turns the Songbook switch on while their account cannot hear of it, and the replay checks that it reaches their account once they are back and never the next person's.
It does not reach the real server's code.
A second program, `NothingLeftReplay`, fills every place the app keeps something, then leaves in each way there is: Sign out with the songs kept or erased, Start over, leaving a group that is open or not, and a sign-in the server ends.
It plays each way as it is, on a phone with no free space, and with the app stopped just before every delete, move and setting it changes and between two writes of the store's file, and then opened again without and with a connection.
Each place has a row in `proofs/cases/app/places.tsv`, which says what each way out does with it and names the lines of the app that write it.
A place that holds something and has no row fails, and so does a row the program puts nothing in; `proofs/cases/app/places.py` fails for a line of the app, its extensions or its packages that keeps something and is named in no row.
A new setting, file or field of the store therefore needs a row before a push passes.
The program stands in for the Keychain, the web, the calendar, the Lock Screen and the system's list of reminders, and a refused new file stands in for a phone with no free space; settings, which iOS writes in a program of its own, are still taken there.
It does not reach what an earlier build of the share panel let web pages keep, which only the panel can clear, at its next opening, a store file the app could not read at all that launch, a phone that was already full when this version of the app was installed, or a write the scan has no pattern for.
R10 holds in the spec for every order of the sign-ins, mutes, lost answers and restarts that `proofs/tla/R10.cfg` allows, because the phone has the server end a sign-in only after its unregister, and keeps its push token while a person is signed in.
The rule lets go of an unregister the phone still owed when the app was closed: the old sign-in is kept in memory only, on purpose.
`proofs/cases/R10.sh` ties it to the app: the program `PushReplay` in `proofs/cases/app/` plays the orders that break the rule in the spec, and other orders like them, on the app's own store, sign-in and push registration, with a pretend server, and holds the rule after every step with no request on its way.
It repeats the lines of `AppDependencies` and `RootView` that tell the push registration of a sign-in, a sign-out, a launch and a return to the app, and it does not reach the real server's code or Apple's.
In R7 and R8, a position and an exit each name the run of stage mode they belong to, and the server ends a set only for an exit of the same run, so a leader's own late exit does not end the lead they tapped for since.
`proofs/tla/R7.cfg` checks two leaders in every order of two taps on Lead the team, one page turn, two openings of stage mode and one lost answer, and `R8.cfg` the same with one tap.
The app names the runs; the server's side is a change in its own repository ([#1505](https://github.com/rojcarranza/praiselineup/issues/1505)), and until it is live there a leader's own late exit still ends the set, as it did before.
The program `FollowReplay` in `proofs/cases/app/` plays the orders in `proofs/cases/R7.txt` and `R8.txt` on two phones made of the app's own stage mode, store and sync files, and `proofs/cases/follow/replay.py` compares what each phone shows and who leads with the spec after every step.
`proofs/cases/R7.sh` and `proofs/cases/R8.sh` run them on every push.
Those orders do not reach the server's own code, which a pretend server that already reads the run stands in for, or the lines of `RootView` and the stage view that start and end a run, which they repeat.
The spec of R7 and R8 leaves out stepping out to another song, a position over four hours old, an older app that does not say how it leads, and stage mode opened again while a send of the last run is still on its way.
R16 holds in the spec for every order of a removal, a leave, a sign-out, a set and a late answer that `proofs/tla/R16.cfg` allows.
In this rule, a person is outside a group for their phone once the phone heard so: its list of groups came without the group, they left the group on it, or their sign-in ended.
`proofs/cases/R16.sh` ties it to the app: the program `OutsideGroupReplay` in `proofs/cases/app/` plays the orders in `proofs/cases/app/outside-group.txt` on the app's own store, sign-in, sync, stage run, widget and share panel files, calendar, reminders and Live Activity, with a pretend server of two churches, and holds the rule after every step with nothing on its way.
Some of the orders play on a phone with no free space: the folder the app shares with its widget and extensions refuses every new file.
It repeats the lines of `AppDependencies` that join `AppGroupLists` to the store and those of `RootView`, `StageView` and the reminder's view that say when each place is drawn again, and stands in for the calendar, the Lock Screen and the system's list of reminders.
It leaves out what the server answers or pushes to a person outside a group, a notification already shown, a calendar date that has passed, which stays as the person's own record, and a calendar the app may no longer write to; a phone with no free space that starts the app again is in `NothingLeftReplay`.
R25 holds for every date with songs that Home lists: stage mode opens for it with no connection, with the setlist and songs the phone last read, and a set that plays goes on when the connection goes.
The spec `proofs/tla/StageOffline.tla` keeps it for every order of new dates, lost connections and restarts that `proofs/tla/R25.cfg` allows, because a sync round keeps the setlist of every date it lists, and lists a date only with its setlist; it also holds that a new date is listed in the end, so the rule is not kept by offering less.
`proofs/cases/R25.sh` ties it to the app: the program `StageReplay` in `proofs/cases/app/` plays the orders in `proofs/cases/app/stage-offline.txt` on the app's own store, sign-in, sync and stage run, with a pretend server of two groups, and holds the rule after every step.
It repeats the lines of `RootView` and `LineupScreen` that start a set, and does not reach what the screen draws, the leader's place, which is R7's and R8's, or the real server's code.
The question about a song a teammate changed, "your version or theirs", waits while a set plays and is asked once the set ends (`Store.conflictToAsk`): iOS shows an alert or the stage mode cover and never both, so an alert would close the set.
In R26, a set plays from the moment the person starts it until they end it, with the app in front, and a sound the person starts there is not the app's own.
R26 holds in the spec for every order of pushes, reminders, sets, saves and midnight that `proofs/tla/R26.cfg` allows; the spec also holds that a question a set held back is asked afterwards, so the rule is not kept by dropping it.
`proofs/cases/R26.sh` ties it to the app: `StageReplay` plays the orders in `proofs/cases/app/stage-quiet.txt` on the app's own store, sync, push and stage run, with the choice of what to ask that the alert itself makes.
The alert and the stage mode cover are drawn by iOS, so the replay repeats the worst an iPhone simulator showed: the alert closes the cover when it comes up, and a set that starts puts the alert away for good, although iOS brought it back after the set in most tries.
`LineupServerGroupUITests` plays both cases on the screen, an iPad's included, with the real server.
The replay starts a set at once: how the app first makes room for it among the alerts and sheets that are up (`docs/TECH-SPEC.md` section 10) is tested in `StageStartTests`, on the app's own root view.
Neither reaches the sounds that `StageView` stops as it opens, or a push that comes while the app is behind another one, which the system shows without asking the app.
R27's proof is of a design of one phone, its dates, its clock and time zone, stage mode, the plans on their way to the system and the server's day-before reminder.
R27 holds in it for every order of these, because a plan waits for the one before it, a reminder comes at the moment it was planned for, and nothing is planned while stage mode runs.
"Any date" in this rule is any date the phone has heard of.
`proofs/cases/R27.sh` ties it to the app: the program `R27Cases` in `proofs/cases/app/` plays the cases in `proofs/cases/R27.txt` on the app's own store, reminder and push code, with a stand-in for the system's notification center, and `proofs/cases/R27.lean` answers the same cases from the proof's design.
It repeats the lines of the views that ask for a new plan and tell the app that stage mode runs.
The cases do not reach the server's code, which decides when the day-before reminder leaves; a push that arrives while stage mode runs behind another app, which the system shows without asking the app; an app stopped halfway through handing over a plan; or a clock that changes for summer time or is set by hand.
R28 and R29 hold in the spec `proofs/tla/DatesAndFeed.tla` for every order of changes, lost answers and switches of the open group that `proofs/tla/R28.cfg` and `R29.cfg` allow.
A row the server refused stays on its author's phone marked Not sent, and counts as something left to send.
In both rules, a phone has read the server once it asked for that kind of row after the last change of one there, and after the server answered its own last change.
A light sync reads the dates and church events; only a full sync reads the feed, the members and the person's role, and R28 also asks that those two were read since they last changed.
The phone reads a group's whole date list again after each read of its members or role, since what changed there changes what a person is given of a date without changing the date (`DateList`).
`proofs/cases/R28.sh` and `R29.sh` tie them to the app: the program `DatesAndFeedReplay` in `proofs/cases/app/` plays the orders in `proofs/cases/app/dates-and-feed.txt` on the app's own store, sign-in and sync, with a pretend server of two churches, and holds both rules after every step.
`R29.sh` runs the lines that name a post and `R28.sh` the others.
`R28.sh` also plays random orders, `proofs/cases/app/random-orders.sh`: the program `RandomOrders` makes up orders of changes to what a group shares (songs, setlists, dates, events, posts, the parts list, people without the app, days away, reports, blocks and live sessions) and to what a person keeps for themselves (typed notes, drawings, song settings with the progress mark, Songbook settings, the Starter songs switch and own songs), on two people's phones and a third phone that either of them, or somebody else, signs in to.
The phones run the app's own store, sign-in and sync with one pretend server of two groups (`PretendServer`), and the program holds the facts the head of its `main.swift` states, across what R1, R5, R16, R18, R19, R20, R28 and R29 say.
An order takes only steps a screen offers: a change by either person, light and full reads, a lost, held or refused answer, offline and back, a role change, another group, a group the owner blocks, leaving, joining, being taken out of a group, signing out and in, and the app closed and opened.
Its seed is fixed and printed, so a push plays the same orders each time; a failing order is printed in its shortest form, and goes into `proofs/cases/app/random-orders.txt`, which each push plays too.
A line there that ends in a task's key is a fault that task mends: the orders that meet it pass until then, and the line fails once the fault is gone.
`Kinds.swift` names every kind of change the app queues: one it does not name does not build, and one it names as played fails the check when no order queued it.
`proofs/cases/app/same-answers.sh` holds the pretend server to the real one: it asks a real server, one of its own on the Mac with an empty database, everything the pretend one was asked in these orders, and fails, naming the request, when an answer differs.
`proofs/cases/app/compared.txt` notes the server version they were compared on, and `R28.sh` refuses a push that changes the pretend server or the pinned version (`ios/Tools/backend-commit`) until `sh ios/Tools/with_local_server.sh sh proofs/cases/app/same-answers.sh` has passed again.
The comparison leaves out what a phone sees when the real server sends the rows of its last two seconds again.
The random orders leave out sharing a note or drawing with the team, which R19's replay plays.
The full run plays many more, from a seed no run had before, and compares 1,000 of its own with the newest server ([TECH-SPEC.md](TECH-SPEC.md), section 16).
`DatesAndFeedReplay` compares a date's words, parts and number of songs, and leaves out which songs a setlist holds, posts by blocked or reported people, the screens that draw the mark, and the real server's code.
R32's proof is of one person's phone in any number of churches and bands, whose refresh reads the catalog of every church they are in and the dates of every group, and it measures the rule against what the owner had set at the last refresh.
The program `R32Cases` in `proofs/cases/app/` plays the cases in `proofs/cases/R32.txt` on the app's own store, sign-in, feature switches and sync, with a pretend server, and `proofs/cases/R32.lean` answers the same cases from the proof's design.
`proofs/cases/R32.sh` compares the two on every push.
R32's cases do not reach the real server's code, a refresh that fails for one group only, or a chart that was open when its licence ended.
`proofs/cases/R18.sh` runs R18's cases through the app's note and drawing rules in the `Domain` package.
R17's and R33's proofs share one design of a phone's libraries, `proofs/Rules/Songs.lean`, and `proofs/cases/R17.sh` and `R33.sh` tie it to the app: they play the cases on the app's own store through the links in `proofs/cases/app/`, and compare every song left, its library, whose words it has and whether the person may change it.
They include the song editor's Save as a new song, by somebody who still leads the group and by somebody who no longer does.
Both leave out what the server changes, any other change of the person's groups or role, and every other save from the song editor or Edit chart; `RemovedGroupSongSaveTests` tries both editors' Save as a new song after each change of the person's groups.
R1's spec, `proofs/tla/FirstSaves.tla`, is checked for up to two edits, one lost answer, one app close and two refusals, by the server or by the phone itself, and `proofs/cases/R1.sh` plays each order of up to three such moves on the app's own store and sync in that same build, and counts what a pretend server made.
Another leader deleting the new thing before its first save is answered is in neither.
R1, R2, R3, R4, R5, R6, R7, R8, R10, R16, R18, R19, R20, R27, R28, R29, R31, R32 and R33 also depend on the server's code, which is in its own repository and which this check cannot hold.
R7 and R16 are not kept or not built in full today, as PRD section 6.6 says under rules 1 and 17.
Listing a rule does not show that the app keeps it.
Three rules of PRD section 6.6 are not listed, and this check does not hold them:

- Rule 7, only leaders and church admins plan, publish and change events: the server decides it, and the app only hides the controls.
- Rule 27, the app ships no restrictively copyrighted song: it is a fact about each bundled song's licence, which no proof can show.
- Rule 31, a church is never charged and joining any group is free: payments are switched off, so no code in the app charges anyone. List it with the work that switches them on.

| Rule | In plain words | Tool | Covers | From |
|---|---|---|---|---|
| R1 | A new song, date or event is made once on the server, however often the phone sends it. | TLA+ | `ios/PraiseLineup/Sync/`, `ios/PraiseLineup/Store/Store+Events.swift`, `ios/PraiseLineup/Store/Store+Dates.swift`, `ios/PraiseLineup/Store/Store+Lineup.swift`, `ios/PraiseLineup/Store/Store.swift` | PRD 6.6 rule 19; FirstSave |
| R2 | The last words a leader saved stay on their phone, or in the question "your version or theirs", until the server has them, the leader lets them go, or the app says the server refused them. | TLA+ | `ios/PraiseLineup/Sync/`, `ios/PraiseLineup/Screens/Library/SongEditorScreen.swift`, `ios/PraiseLineup/Store/Store.swift`, `ios/PraiseLineup/Store/Store+Lineup.swift`, `ios/PraiseLineup/Store/Store+ChartEdit.swift`, `ios/PraiseLineup/Store/Store+JustMe.swift`, `ios/PraiseLineup/Store/Store+TempoTarget.swift`, `ios/PraiseLineup/Screens/Song/ChartEditSession.swift` | PRD 6.6 rule 20; SongSync |
| R3 | A save never replaces a teammate's version of a song that the person who saved was not shown; for setlists, dates and events the last save wins. | TLA+ | `ios/PraiseLineup/Sync/`, `ios/PraiseLineup/Screens/Library/SongEditorScreen.swift`, `ios/PraiseLineup/Store/Store.swift`, `ios/PraiseLineup/Store/Store+Lineup.swift`, `ios/PraiseLineup/Store/Store+ChartEdit.swift`, `ios/PraiseLineup/Store/Store+JustMe.swift`, `ios/PraiseLineup/Store/Store+TempoTarget.swift`, `ios/PraiseLineup/Store/Store+SongOrder.swift`, `ios/PraiseLineup/Screens/Song/ChartEditSession.swift`, `ios/PraiseLineup/Screens/Song/SongOrderSheet.swift` | PRD 6.6 rule 21; SongSync |
| R4 | The team never reads a setlist edit before a leader publishes it, except that a key or tempo change for one song, or a change to the sets, on a published setlist reaches the team at once, and an edit made while it says Publishing goes to the team with that publish. | TLA+ | `ios/PraiseLineup/Sync/`, `ios/Packages/Domain/Sources/Domain/Schedule.swift`, `ios/PraiseLineup/Store/Store+Lineup.swift`, `ios/PraiseLineup/Store/Store+TempoTarget.swift` | PRD 6.6 rule 22; SetlistSync |
| R5 | A phone with nothing left to send that has read the server since its last change shows the songs the server holds. | TLA+ | `ios/PraiseLineup/Sync/`, `ios/PraiseLineup/Screens/Library/SongEditorScreen.swift`, `ios/PraiseLineup/Store/Store.swift`, `ios/PraiseLineup/Store/Store+Lineup.swift`, `ios/PraiseLineup/Store/Store+ChartEdit.swift`, `ios/PraiseLineup/Store/Store+JustMe.swift`, `ios/PraiseLineup/Store/Store+TempoTarget.swift` | PRD 6.6 rule 23; SongSync |
| R6 | A phone with nothing left to send that has read the server since its last change shows the setlists the server holds. | TLA+ | `ios/PraiseLineup/Sync/`, `ios/Packages/Domain/Sources/Domain/Schedule.swift`, `ios/PraiseLineup/Store/Store+Lineup.swift`, `ios/PraiseLineup/Store/Store+TempoTarget.swift` | PRD 6.6 rule 23; SetlistSync |
| R7 | When a leader tapped Lead the team, they keep the lead until another leader taps it later, they leave, or their phone sends nothing for four hours. A tap slowed on its way to the server counts as later by the time it was on its way. | TLA+ | `ios/PraiseLineup/Screens/Stage/FollowState.swift`, `ios/PraiseLineup/Screens/Stage/LeaderFollow.swift`, `ios/PraiseLineup/Sync/SyncEngine.swift`, `ios/PraiseLineup/Sync/SyncModels.swift`, `ios/PraiseLineup/Sync/SavedState+Sync.swift`, `ios/PraiseLineup/App/RootView.swift` | PRD 6.6 rule 17; FollowTheLeader |
| R8 | At most one phone says it leads the team, once both phones heard from the server after the last change. | TLA+ | `ios/PraiseLineup/Screens/Stage/FollowState.swift`, `ios/PraiseLineup/Screens/Stage/LeaderFollow.swift`, `ios/PraiseLineup/Sync/SyncEngine.swift`, `ios/PraiseLineup/Sync/SyncModels.swift`, `ios/PraiseLineup/Sync/SavedState+Sync.swift`, `ios/PraiseLineup/App/RootView.swift` | PRD 6.6 rule 18; FollowTheLeader |
| R9 | Signing out takes every group's songs, dates and feed off the phone. | TLA+ | `ios/PraiseLineup/Account/AccountModel.swift`, `ios/PraiseLineup/Account/APIClient.swift`, `ios/PraiseLineup/Sync/SyncEngine.swift`, `ios/PraiseLineup/Sync/GroupScope.swift`, `ios/PraiseLineup/Store/Store+Team.swift`, `ios/PraiseLineup/Store/Store+Groups.swift`, `ios/PraiseLineup/Store/Store.swift`, `ios/PraiseLineup/Store/HeldMarks.swift`, `ios/PraiseLineup/Store/StoreFile.swift`, `ios/PraiseLineup/App/DeviceErase.swift`, `ios/PraiseLineup/App/AppDependencies.swift`, `ios/PraiseLineup/Listen/SpotifyListen.swift` | PRD 6.6 rule 10; SessionGroups |
| R10 | Signing out stops pushes to that person on that phone; after a sign-out without a connection they stop once the server hears it, which it does not if the app is closed first. | TLA+ | `ios/PraiseLineup/Notifications/PushDevice.swift`, `ios/PraiseLineup/Notifications/PushModel.swift`, `ios/PraiseLineup/Notifications/NotificationSettings.swift`, `ios/PraiseLineup/Account/AccountModel.swift` | PRD 6.6 rule 10; PushRegistration |
| R11 | A phone shows a person only the groups and data read with their own sign-in. | TLA+ | `ios/PraiseLineup/Account/AccountModel.swift`, `ios/PraiseLineup/Account/APIClient.swift`, `ios/PraiseLineup/Sync/GroupScope.swift`, `ios/PraiseLineup/Sync/SyncEngine.swift`, `ios/PraiseLineup/Store/Store+Groups.swift`, `ios/PraiseLineup/Store/Store+Team.swift`, `ios/PraiseLineup/Store/HeldMarks.swift`, `ios/PraiseLineup/Store/StoreFile.swift` | PRD 6.6 rule 11; SessionGroups |
| R12 | The tuner's microphone is open only while its page shows, and never during a call. | TLA+ | `ios/Packages/PracticeAudio/Sources/PracticeAudio/`, `ios/PraiseLineup/Screens/Tools/ToolsScreen.swift`, `ios/PraiseLineup/Screens/Stage/StageView.swift`, `ios/PraiseLineup/App/TunerPlays.swift` | PRD 6.6 rule 12; SoundSession |
| R13 | Nothing a person brings to Add song is saved before they tap Save. | TLA+ | `ios/PraiseLineup/Import/`, `ios/PraiseLineup/Screens/Library/`, `ios/PraiseLineup/App/Shell.swift`, `ios/Packages/Domain/Sources/Domain/SongEditorSession.swift` | PRD 6.6 rule 25; AddSongIntake |
| R14 | A file the app could not read fully is never saved with chords missing. | TLA+ | `ios/PraiseLineup/Import/`, `ios/PraiseLineup/Screens/Library/`, `ios/Packages/ChordKit/Sources/ChordKit/ChordPro.swift`, `ios/Packages/ChordKit/Sources/ChordKit/ChordsAboveWords.swift` | PRD 6.6 rule 26; AddSongIntake |
| R15 | At most two task simulators run at once on a Mac, those of other apps that use these scripts included. | TLA+ | `ios/Tools/task_simulator.sh` | AGENTS.md; TaskSimulators |
| R16 | A group's songs, dates and feed are shown to nobody outside the group. | TLA+ | `ios/PraiseLineup/Store/Store+Groups.swift`, `ios/PraiseLineup/Store/Store+Team.swift`, `ios/PraiseLineup/Notifications/`, `ios/PraiseLineup/App/StageShortcut.swift`, `ios/PraiseLineup/App/StageActivity.swift`, `ios/PraiseLineup/App/SharedSongs.swift`, `ios/PraiseLineup/App/DeviceErase.swift`, `ios/PraiseLineup/App/AppDependencies.swift`, `ios/PraiseLineup/Import/ShareHandOff.swift`, `ios/PraiseLineup/Screens/Song/SongToolbar.swift`, `ios/PraiseLineupWidget/`, `ios/PraiseLineupNotifications/`, `ios/Shared/` | PRD 6.6 rule 1 |
| R17 | A song in a group's library stays in that group: it is never copied to a person's own songs, another group or the Songbook. | Lean | `ios/PraiseLineup/Store/Store.swift`, `ios/PraiseLineup/Store/Store+Groups.swift`, `ios/PraiseLineup/Store/Store+Combine.swift`, `ios/Packages/Domain/Sources/Domain/LibrarySong.swift`, `ios/PraiseLineup/Store/Store+JustMe.swift`, `ios/PraiseLineup/Store/Store+FirstSongs.swift`, `ios/PraiseLineup/Store/Store+Lineup.swift`, `ios/PraiseLineup/Store/Store+ChartEdit.swift`, `ios/PraiseLineup/Store/Store+SongOrder.swift`, `ios/PraiseLineup/Sync/Store+SongEditor.swift`, `ios/PraiseLineup/Sync/Store+Sync.swift`, `ios/PraiseLineup/Sync/SavedState+Sync.swift`, `ios/PraiseLineup/Screens/Library/CombineScreen.swift`, `ios/PraiseLineup/Screens/Library/SongEditorScreen.swift`, `ios/PraiseLineup/Screens/Song/SongPageModel.swift`, `ios/Packages/Domain/Sources/Domain/SongEditorSession.swift` | PRD 6.6 rule 2 |
| R18 | A private note, drawing or chord mark is shown to nobody else until its author shares it with the group. | Lean | `ios/PraiseLineup/Store/InkStore.swift`, `ios/PraiseLineup/Store/LineNotesStore.swift`, `ios/PraiseLineup/Store/Store+InkSteps.swift`, `ios/PraiseLineup/Screens/Song/SongPageSheets.swift`, `ios/PraiseLineup/Screens/Song/SongSheets.swift`, `ios/PraiseLineup/Screens/Song/ChartEditSession.swift`, `ios/PraiseLineup/Sync/NoteCopy.swift`, `ios/PraiseLineup/Sync/SyncEngine.swift`, `ios/PraiseLineup/Sync/SavedState+Sync.swift`, `ios/Packages/Domain/Sources/Domain/Ink.swift`, `ios/Packages/Domain/Sources/Domain/InkSteps.swift`, `ios/Packages/Domain/Sources/Domain/LineNotes.swift` | PRD 6.6 rule 3 |
| R19 | A person's progress marks, practice days and practice tempos are never shown to a band, a church or its leader; a ready mark is the only practice signal a team shares. | Lean | `ios/PraiseLineup/Sync/SavedState+Sync.swift`, `ios/PraiseLineup/Sync/SyncModels.swift`, `ios/PraiseLineup/Sync/SyncEngine.swift`, `ios/PraiseLineup/Store/Store+TempoTarget.swift`, `ios/PraiseLineup/Screens/Song/SongDock.swift`, `ios/PraiseLineup/Screens/Tools/MetronomeTool.swift`, `ios/Packages/Domain/Sources/Domain/ReadyMarks.swift` | PRD 6.6 rule 4 |
| R20 | The app never lowers a person's progress mark. | TLA+ | `ios/PraiseLineup/Store/Store.swift`, `ios/PraiseLineup/Store/Store+SongProgress.swift`, `ios/PraiseLineup/Store/InkStore.swift`, `ios/PraiseLineup/Sync/SavedState+Sync.swift`, `ios/PraiseLineup/Sync/SyncEngine.swift`, `ios/PraiseLineup/Sync/SyncModels.swift`, `ios/PraiseLineup/Sync/Store+StarterPrefs.swift`, `ios/Packages/Domain/Sources/Domain/SongPrefs.swift`, `ios/Packages/Domain/Sources/Domain/SongProgress.swift` | PRD 6.6 rule 5 |
| R21 | A person's own key, capo, lyrics view or practice tempo never changes what the rest of the team sees or hears. | Lean | `ios/Packages/Domain/Sources/Domain/SongPrefs.swift`, `ios/Packages/ChordKit/Sources/ChordKit/Chord.swift`, `ios/Packages/ChordKit/Sources/ChordKit/PitchSpelling.swift`, `ios/PraiseLineup/Screens/Song/SongContext.swift`, `ios/PraiseLineup/Screens/Song/SongPageSheets.swift`, `ios/PraiseLineup/Screens/Stage/LeaderFollow.swift`, `ios/PraiseLineup/Screens/Stage/StageSession.swift`, `ios/PraiseLineup/Store/Store+Lineup.swift`, `ios/PraiseLineup/Store/Store+TempoTarget.swift`, `ios/PraiseLineup/Sync/SavedState+Sync.swift`, `ios/PraiseLineup/Sync/SyncEngine.swift` | PRD 6.6 rule 6 |
| R22 | Analytics are anonymous counts, sent only while signed in, and never carry a name, a group's song, post text or a note. | Lean | `ios/PraiseLineup/Analytics/`, `ios/PraiseLineup/Account/Session.swift` | PRD 6.6 rule 8 |
| R23 | Start over leaves none of the person's songs, choices or marks on the device. | Lean | `ios/PraiseLineup/App/DeviceErase.swift`, `ios/PraiseLineup/App/AppDependencies.swift`, `ios/PraiseLineup/Store/Store.swift`, `ios/PraiseLineup/Store/Store+Team.swift`, `ios/PraiseLineup/Store/StoreFile.swift`, `ios/PraiseLineup/Import/ShareHandOff.swift`, `ios/PraiseLineup/Listen/SpotifyListen.swift`, `ios/PraiseLineup/Store/HeldMarks.swift` | PRD 6.6 rule 9 |
| R24 | Chord timing a phone works out stays on that phone until a member saves it to the group's chart. | TLA+ | `ios/PraiseLineup/Listen/ChordTimer.swift`, `ios/PraiseLineup/Listen/ChordTimingMachine.swift`, `ios/Packages/ChordKit/Sources/ChordKit/ChordFitOutcome.swift`, `ios/PraiseLineup/Screens/Song/SongContext.swift`, `ios/PraiseLineup/Screens/Song/SongChartPane.swift`, `ios/PraiseLineup/Screens/Song/SongPageHooks.swift`, `ios/PraiseLineup/Screens/Song/SongPageSheets.swift`, `ios/PraiseLineup/Store/Store+SongOrder.swift` | PRD 6.6 rule 13 |
| R25 | Stage mode works without a connection, and a missing connection never blocks it. | TLA+ | `ios/PraiseLineup/Screens/Stage/`, `ios/PraiseLineup/App/RootView.swift`, `ios/PraiseLineup/App/StageShortcut.swift`, `ios/PraiseLineup/Account/AccountModel.swift`, `ios/PraiseLineup/Store/Store+JustMe.swift`, `ios/PraiseLineup/Store/Store+Lineup.swift`, `ios/PraiseLineup/Screens/Groups/LineupScreen.swift`, `ios/PraiseLineup/Screens/Lineup/DateScreens.swift` | PRD 6.6 rule 14 |
| R26 | The app never shows a notification, pop-up or sound of its own in stage mode. | TLA+ | `ios/PraiseLineup/Notifications/`, `ios/PraiseLineup/Screens/Stage/`, `ios/PraiseLineup/App/RootView.swift`, `ios/PraiseLineup/Sync/SongConflictAlert.swift`, `ios/PraiseLineup/Listen/ListenStrip.swift`, `ios/PraiseLineup/Listen/RecordingSession.swift`, `ios/PraiseLineupNotifications/` | PRD 6.6 rule 15 |
| R27 | A reminder from the app never arrives during stage mode or in the 3 hours before any date. | Lean | `ios/PraiseLineup/Notifications/PracticeReminder.swift`, `ios/PraiseLineup/Notifications/PushModel.swift`, `ios/PraiseLineup/Store/Store+Dates.swift`, `ios/PraiseLineup/Store/Store+Groups.swift`, `ios/PraiseLineup/Store/Store+TodaysPractice.swift`, `ios/PraiseLineup/App/PraiseLineupApp.swift`, `ios/PraiseLineup/Account/AccountModel.swift`, `ios/Packages/Domain/Sources/Domain/PracticeModel.swift`, `ios/Packages/Domain/Sources/Domain/TodaysPractice.swift`, `ios/PraiseLineupNotifications/` | PRD 6.6 rule 16 |
| R28 | A phone with nothing left to send that has read the server since its last change shows the dates and church events the server holds. | TLA+ | `ios/PraiseLineup/Sync/`, `ios/PraiseLineup/Store/Store+Dates.swift`, `ios/PraiseLineup/Store/Store+Events.swift`, `ios/PraiseLineup/Store/Store+Groups.swift`, `ios/PraiseLineup/Store/GroupDateSummary.swift`, `ios/PraiseLineup/Account/AccountModel.swift`, `ios/Packages/Domain/Sources/Domain/Schedule.swift`, `ios/Packages/Domain/Sources/Domain/GroupEvent.swift` | PRD 6.6 rule 23 |
| R29 | A phone with nothing left to send that has read the server since its last change shows the feed the server holds. | TLA+ | `ios/PraiseLineup/Sync/`, `ios/PraiseLineup/Store/Store+Team.swift`, `ios/PraiseLineup/Account/AccountModel.swift` | PRD 6.6 rule 23 |
| R30 | Leaving a group keeps every song of your own. | TLA+ | `ios/PraiseLineup/Store/Store.swift`, `ios/PraiseLineup/Store/Store+Groups.swift`, `ios/PraiseLineup/Store/Store+JustMe.swift`, `ios/PraiseLineup/Sync/Store+Sync.swift`, `ios/PraiseLineup/Sync/SavedState+Sync.swift`, `ios/PraiseLineup/Account/AccountModel.swift`, `ios/PraiseLineup/Store/Store+FirstSongs.swift`, `ios/PraiseLineup/Store/Store+Team.swift`, `ios/PraiseLineup/App/SharedSongs.swift`, `ios/PraiseLineup/Screens/Library/SongEditorScreen.swift`, `ios/PraiseLineup/Screens/Library/LibraryScreen.swift`, `ios/PraiseLineup/Screens/Library/ImportReviewScreen.swift`, `ios/PraiseLineup/Screens/Library/CombineScreen.swift`, `ios/PraiseLineup/Import/ImportRun.swift`, `ios/PraiseLineup/Import/ShareImport.swift`, `ios/PraiseLineup/Import/ShareHandOff.swift`, `ios/PraiseLineupShare/` | PRD 6.6 rule 24 |
| R31 | A song keeps its title, writers, copyright line and CCLI song number. | Lean | `ios/PraiseLineup/Import/`, `ios/PraiseLineup/Sync/SavedState+Sync.swift`, `ios/PraiseLineup/Sync/SyncModels.swift`, `ios/PraiseLineup/Sync/Store+SongEditor.swift`, `ios/PraiseLineup/Store/Store.swift`, `ios/PraiseLineup/Store/Store+Lineup.swift`, `ios/PraiseLineup/Store/Store+ChartEdit.swift`, `ios/PraiseLineup/Screens/Library/SongEditorScreen.swift`, `ios/PraiseLineup/Screens/Song/ChartEditSession.swift`, `ios/PraiseLineup/Account/OwnerCatalog.swift`, `ios/Packages/Domain/Sources/Domain/Song.swift`, `ios/Packages/Domain/Sources/Domain/SongCredits.swift`, `ios/Packages/Domain/Sources/Domain/SongEditorDraft.swift`, `ios/Packages/Domain/Sources/Domain/CCLINumber.swift`, `ios/Packages/ChordKit/Sources/ChordKit/ChordPro.swift`, `ios/Packages/ChordKit/Sources/ChordKit/ChordPro+Credits.swift`, `ios/PraiseLineupShare/` | PRD 6.6 rule 28 |
| R32 | A licensed catalog song is shown only to church groups and only while its licence runs, except on dates that already play it. | Lean | `ios/PraiseLineup/Sync/SyncEngine.swift`, `ios/PraiseLineup/Sync/SavedState+Sync.swift`, `ios/PraiseLineup/Sync/Store+Sync.swift`, `ios/PraiseLineup/Store/SongsModelBuild.swift`, `ios/PraiseLineup/Store/Store+Library.swift`, `ios/PraiseLineup/Store/Store+Groups.swift`, `ios/PraiseLineup/Account/AppStatus.swift`, `ios/Packages/Domain/Sources/Domain/SongLicence.swift`, `ios/Packages/Domain/Sources/Domain/SongsReadModel.swift` | PRD 6.6 rule 29 |
| R33 | Nobody in a group can change, delete or copy a licensed catalog song. | Lean | `ios/PraiseLineup/Screens/Library/CombineScreen.swift`, `ios/PraiseLineup/Screens/Song/`, `ios/PraiseLineup/Store/Store.swift`, `ios/PraiseLineup/Store/Store+TempoTarget.swift`, `ios/PraiseLineup/Store/Store+JustMe.swift`, `ios/PraiseLineup/Store/Store+FirstSongs.swift`, `ios/PraiseLineup/Store/Store+Groups.swift`, `ios/PraiseLineup/Store/Store+Combine.swift`, `ios/Packages/Domain/Sources/Domain/LibrarySong.swift`, `ios/PraiseLineup/Store/Store+Lineup.swift`, `ios/PraiseLineup/Store/Store+SongOrder.swift`, `ios/PraiseLineup/Store/AreaStores.swift`, `ios/PraiseLineup/Store/SongsModelBuild.swift` | PRD 6.6 rule 30 |
