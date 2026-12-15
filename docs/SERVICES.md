# Services and accounts

Every outside service the PraiseLineup app and its release depend on, with its dashboard, what it is used for, how to set it up from scratch, and where its settings or secrets live.
Checked against the code and scripts on 14 November 2026.

Values are never written here.
Where a value is a secret, [SECRETS.md](SECRETS.md) says where it is kept.
Bundle ids, team ids, project ids and public addresses are written out, because they are not secrets.

Items marked **unverified** come from the project's own notes or from general knowledge, and nobody has checked them against the live dashboard for this page.

The server is a separate repository.
Its services (Google Cloud Run, Neon Postgres, the push key, the backend's own secrets) are listed at the end, with a link to the backend's documentation.

## Apple

### Apple Developer Program

- **Dashboard:** [developer.apple.com/account](https://developer.apple.com/account)
- **Used for:** the paid membership that owns team `GS774V78F4`.
  It issues the App ID, the extension App IDs, the App Group, signing certificates and profiles, the device registrations, and it is required for TestFlight.
- **Identifiers the project uses:**

| Identifier | Value | Where |
|---|---|---|
| Team | `GS774V78F4` | `DEVELOPMENT_TEAM` in `ios/PraiseLineup.xcodeproj` |
| App | `com.rojcarranza.praiselineup` | `PRODUCT_BUNDLE_IDENTIFIER` |
| Widget | `com.rojcarranza.praiselineup.widget` | the widget target |
| Notification service | `com.rojcarranza.praiselineup.notifications` | the notifications target |
| Share extension | `com.rojcarranza.praiselineup.share` | the share target (PLS-689). Automatic signing may register it; if a release upload refuses it, register it by hand (unverified) |
| App Group | `group.com.rojcarranza.praiselineup` | the four extension and app entitlements files |
| Associated domains | the test host (Debug) and the live host (Release) | `ios/PraiseLineup.entitlements` and `ios/PraiseLineup.Release.entitlements` |

- **Capabilities the App ID needs:**

| Capability | Who needs it | Why |
|---|---|---|
| Sign in with Apple | App | `com.apple.developer.applesignin` |
| Push Notifications | App | `aps-environment` (see APNs below) |
| App Groups | App, widget, notification extension, share extension | Shared files for the widget, the reminders and songs saved in the share sheet |
| Associated Domains | App | `applinks:` so invite links open the app |
| MusicKit | App | Apple Music in Listen, setlist playlists and New releases. Ticked on the App ID in the portal; there is no entitlements key for it |
| In-App Purchase | App | Plus, when it is switched on. Off in every shipped build |

- **Set up from scratch:**
  1. Enrol in the Apple Developer Program and pay the membership.
     Note the team id.
  2. Under Identifiers, register the App ID for the app and the three extension App IDs.
     Give each the bundle ids above.
  3. Enable the capabilities in the table on the App IDs.
     Create the App Group and add it to the App and all three extension IDs.
  4. Add the two associated domains to the App ID once the server's hosts exist (see the server section).
  5. Under Devices, register each iPhone or iPad, or let the install script add them (see [iphone-and-testflight.md](iphone-and-testflight.md)).
  6. In Xcode, sign in to the Apple Account that holds the membership (Xcode > Settings > Apple Accounts).
     Keep **Automatically manage signing** on.
- **If the team or bundle id changes:** the team id, the bundle ids, the App Group name, both associated-domain hosts, the Keychain service names and the Focus and URL schemes all live in code.
  Changing them is a project change, not a portal change alone.

### App Store Connect

- **Dashboard:** [appstoreconnect.apple.com](https://appstoreconnect.apple.com)
- **Used for:** the app record named PraiseLineup, TestFlight builds and testers, the App Privacy answers, the listing, the review notes, and the Plus in-app purchase when payments are on.
- **Set up from scratch:**
  1. Accept any agreement waiting under **Business**.
     The Account Holder must accept the latest one first, and the paid-apps agreement is needed before any in-app purchase.
  2. Under **Apps**, add a new iOS app: name PraiseLineup, bundle id `com.rojcarranza.praiselineup`, a SKU of your own that you will not reuse, and Full Access.
  3. Fill in the Test Information (beta description and feedback email) on the TestFlight tab.
  4. Answer App Privacy consistently with `ios/PraiseLineup/PrivacyInfo.xcprivacy` and [app-store/privacy-label.md](app-store/privacy-label.md).
  5. For Plus, create one non-consumable product with the id `com.rojcarranza.praiselineup.plus`.
     **Not created, and on hold:** the captain's standing direction is that payment work stays off until the captain says otherwise.
     The app's switch is `ios/PraiseLineup/Purchase/Payments.swift`.
- **Current state:** builds have been uploaded; what is done and what is not yet confirmed is in [iphone-and-testflight.md](iphone-and-testflight.md).

### TestFlight

- **Dashboard:** the TestFlight tab of the app in App Store Connect.
  Testers use the TestFlight app; the public overview is at [testflight.apple.com](https://testflight.apple.com).
- **Used for:** test copies for the owner's church (internal, automatic distribution) and interview churches (external, with TestFlight App Review for the first build of a version).
- **Set up from scratch:** create an internal group with automatic distribution, add yourself, then an external group when others need it.
  Steps: [iphone-and-testflight.md](iphone-and-testflight.md), part 2.
- **Limits Apple sets:** 100 internal and 10,000 external testers; a build works for 90 days; a tester can install on up to 30 devices.

### Xcode, the Apple Account and devices

- **Xcode:** version 27.1 or newer, from the Mac App Store or [developer.apple.com/xcode](https://developer.apple.com/xcode/).
  The command-line build expects `DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer` ([AGENTS.md](../AGENTS.md), "Build and test").
- **Used for:** building, signing, archiving, running on devices, and the simulators the tests use.
- **App Store Connect key (PLS-912):** `release.py upload` run with the release login signs and uploads with an App Store Connect team key (Admin role) instead of Xcode's Apple Account, so no sign-in is needed on the Mac; where it is kept and how it is made are in [SECRETS.md](SECRETS.md), "The release login and the App Store Connect key".
- **Devices:** iPhone and iPad on iOS or iPadOS 27 or later.
  Pairing and Developer Mode are in [iphone-and-testflight.md](iphone-and-testflight.md) part 1.

### Sign in with Apple

- **Dashboard:** the App ID in Certificates, Identifiers & Profiles (see above).
  No key or secret is needed in the app.
- **Used for:** the account.
  The app sends Apple's identity token, a nonce and the authorization code to `POST /auth/apple`; the backend checks them.
- **Set up:** the capability on the App ID, and the entitlement already in `ios/PraiseLineup.entitlements`.
  The backend's side is in its documentation.

### Apple Push Notification service (APNs)

- **Dashboard:** the Push Notifications capability on the App ID, and the push key in Apple's portal (Keys).
  The key itself is held by the backend, see below.
- **Used for:** lineup published, rota changes, moved dates, announcements, new church events, team posts, reports to leaders and day-before reminders.
- **App side:** `aps-environment` is `development` in both entitlements files.
  Xcode switches it for distribution; the app tells the server `sandbox` for debug builds and `production` otherwise (`ios/PraiseLineup/Notifications/PushModel.swift`).
  Whether the live server reaches TestFlight phones is **unverified** ([iphone-and-testflight.md](iphone-and-testflight.md)).

### MusicKit (Apple Music)

- **Dashboard:** the MusicKit service ticked on the App ID in Certificates, Identifiers & Profiles.
- **Used for:** the Listen sheet's Apple Music search and playback, making an Apple Music playlist from a setlist, and the New releases sheet (catalog search for an artist by name, then its latest release, albums and singles; only the name is sent).
- **Set up:** tick MusicKit on the App ID.
  No key and no secret.
  The usage text is `NSAppleMusicUsageDescription` in `ios/Info.plist`.
  MusicKit does not play in the simulator.

### StoreKit (Plus)

- **Dashboard:** the product in App Store Connect (not yet created, see above).
- **Used for:** Plus, one non-consumable purchase.
  The app reads entitlements at launch and sends the signed transaction to `POST /plus/purchase`.
- **Local test file:** `ios/PraiseLineupTests/Plus.storekit`, attached to the scheme.
- **Current state:** off in every build (`Payments.releaseEnabled = false`).
  Payment work is on hold.

## Google

### Google Cloud, OAuth client for Sign in with Google

- **Dashboard:** [console.cloud.google.com](https://console.cloud.google.com), APIs and services > Credentials and OAuth consent screen.
  **Unverified:** the Google Cloud project's name and whether it is the same project that hosts the backend.
- **Used for:** Sign in with Google.
  The app opens Google's page for the app's iOS OAuth client, asks for `openid profile`, and posts the ID token to `POST /auth/google`.
- **Set up from scratch:**
  1. Create or pick a Google Cloud project.
  2. Configure the OAuth consent screen.
     While it is in **Testing**, only the test users you list can sign in; add the owner's and the testers' Google accounts.
  3. Create an OAuth client of type **iOS** with the bundle id `com.rojcarranza.praiselineup`.
  4. Copy the client id into Infisical as `GOOGLE_IOS_CLIENT_ID` in the `dev` environment.
     Never into git (see [SECRETS.md](SECRETS.md)).
  5. Run `sh ios/Tools/write_google_config.sh` to write it into the git-ignored `ios/Config/Google.local.xcconfig`.
     The install scripts and `release.py upload` run it before each build.
- **Without the id:** the build offers Sign in with Apple only.
- **Redirect:** Google returns to the client id in reversed form, `com.googleusercontent.apps.<id>:/oauthredirect`.
  The app's URL scheme follows from the id, so it needs no separate setting.

## Spotify

### Spotify for Developers

- **Dashboard:** [developer.spotify.com/dashboard](https://developer.spotify.com/dashboard)
- **Used for:** the in-app player.
  A person connects their Spotify account in Settings.
  The app then plays a recording they picked, through the Spotify iOS SDK's App Remote.
  It also searches titles with the Web API, and reads the account's name.
  Premium is not read from the Web API (Spotify removed `product` from the user object for new apps): the Spotify app's `fetchCapabilities` (`canPlayOnDemand`) says it after the App Remote connects, and Play refuses a free account then.
  Connect Spotify is in Settings and in Listen.
  Nothing the app gets from Spotify (a pick's title, artist, length or address, the account's name) is sent to the app's server, LRCLIB, ReccoBeats or any other service (Spotify's Developer Terms IV.2.5 and Developer Policy III.5 and III.9): chord timing and song parts use only the lineup's link, the song's own title and artist, or an Apple Music pick.
- **Terms:** the app stays on Spotify's Personal (development) tier.
  Using Spotify in the app means agreeing to the app's terms of use at `https://praiselineup.com/terms` (`PLContact.termsOfUse`), linked from Settings > Spotify and from Connect Spotify in Listen; the privacy policy's Spotify section says what is kept and where.
- **Endpoints the app calls:** `https://accounts.spotify.com/authorize`, `https://accounts.spotify.com/api/token`, `https://api.spotify.com/v1/search`, `https://api.spotify.com/v1/me`.
  The app also opens `https://open.spotify.com` links, and asks iOS whether the Spotify app is installed through the `spotify` query scheme.
- **Set up from scratch:**
  1. Create an app in the dashboard, with a name and a description of your own.
  2. Add the redirect URI `praiselineup-spotify://callback`.
     The app uses PKCE, so it needs no client secret.
  3. Copy the client id into Infisical as `SPOTIFY_CLIENT_ID` in the `dev` environment.
  4. Run `sh ios/Tools/write_spotify_config.sh`, which writes the git-ignored `ios/Config/Spotify.local.xcconfig`.
     The install scripts and `release.py upload` run it before each build.
- **Limits:** development mode allows five accounts, and the player needs Spotify Premium ([TECH-SPEC.md](TECH-SPEC.md) section 8; Spotify's quota modes page is in section 23).
- **Brand rules:** Spotify's design guidelines (developer.spotify.com/documentation/design) require its icon beside any Spotify track, artist or cover art in a playing view.
  The player bar shows the icon (`SpotifyMark` in `ios/PraiseLineup/Assets.xcassets`, Spotify's own black and white PNGs from its developer download, at least 21 points, beside Open in Spotify) and the cover art whole with 4-point corners, never covered by controls.
  Stage mode shows the same while a Spotify recording plays: the cover, track, artist, the icon and Open in Spotify under the top bar (`Screens/Stage/StageNowPlaying.swift`).
  Listen shows the icon as an Open in Spotify link beside each Spotify result and the saved pick (`SpotifyTrackLink` in `Listen/ListenSheet.swift`).
  The design is the `spotify-attribution` card in `design-system/delivered/components/music/`.
- **Scopes the app asks for:** `app-remote-control user-read-private`.
- **The SDK:** `spotify/ios-sdk`, exact version 5.0.1, pinned in the project and in `ios/PraiseLineup.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved`.
  It is the only Swift package the app uses.

## LRCLIB

### LRCLIB (lrclib.net)

- **Dashboard:** none.
  It is a free, public library of timed lyrics that people post, read with no account, no key and no sign-in ([lrclib.net](https://lrclib.net)).
- **Used for:** timing a song's chords from its recording, the one picked from Apple Music in Listen (a Spotify pick is never sent) or else the one found from the lineup's link or ReccoBeats' search (PLS-706 part 2, PLS-767 parts 3 and 4, see ReccoBeats below; on for everyone since 0.6.0, PLS-1084): each phone asks when the song shows and ahead of time for the next lineup's songs, one song at a time, with no button; the request is made only for this timing, and the chord light never follows a recording (Spotify's developer policy III.6 and its compliance tips, Apple's DPLA 3.3.6(D); PLS-786).
  The app sends one `GET https://lrclib.net/api/search?track_name=<title>&artist_name=<artist>` with the title and artist of that recording, and nothing else: no account, no song id, no chart.
  It reads the answer's `syncedLyrics` (LRC text) and fits the chart to it on the phone (`Listen/LRCLib.swift`, `ChordKit/ChordTiming.swift`).
  The same request is made once more while an Apple Music recording plays (PLS-786 piece 2, behind the `listen-parts` switch; `SongPartsSource`, `ChordKit/SongParts.swift`), with the title and artist the player reports for the recording that plays; a Spotify recording gets no part buttons and no request (PLS-1065), to find where it sings each section of the chart; the answer is held in memory for the song page and not kept.
  The lyrics themselves are not kept: the phone keeps only the beats and play order it worked out (`ChordTimingStore`, one file in the app's caches, never synced, replaced when the chart, the recording or the method version changes, and deleted when the phone is erased by Start over or an erasing sign-out or delete), and nothing is written into the team's chart.
- **Setup:** none.
  The app sends `User-Agent: PraiseLineup (iOS)`, as LRCLIB asks every client to say which app it is.
- **Limits:** the lyrics are posted by its users, so a song may have none, or lyrics of another recording; the app then leaves the chart as built and says nothing.
  LRCLIB states no rate limit for reads.
  It sees the device's network address on each call.
  Its terms: lrclib.net's documentation (read 12 December 2026) offers the API to anyone with no key or sign-in and asks only for a User-Agent that names the app, which the app sends; it states no restriction on an app's commercial use.
  **Unverified:** the posted lyrics' own copyright, which the service does not license.
  No licence of timed lyrics from Musixmatch was bought.

## ReccoBeats

### ReccoBeats (api.reccobeats.com)

- **Dashboard:** none.
  A free tempo-by-track service, read with no account, no key and no sign-in ([reccobeats.com](https://reccobeats.com)).
- **Used for:** a recording's tempo, so a phone can fit a chart to the recording's timed lyrics at the pace the band plays (PLS-767 part 1; on for everyone since 0.6.0, PLS-1084).
  `Listen/RecordingTempo.swift` sends `GET /v1/track/search?searchText=<title>&size=25` with the recording's title, keeps the tracks whose artist and length (within 3 seconds) are the recording's, then `GET /v1/audio-features?ids=<ids>` and reads `tempo`.
  Only the title and those track ids are sent: no artist, account, team or chart.
  A song with no artist is not looked up.
  The automatic timing of every shown song and of the next lineup's songs (`Listen/ChordTimer.swift`), and the Listen clock, ask for it (only for a song with a recording, by the pick, link or search below) and time the chart at it (`RecordingPace`); a failed lookup times the chart at its own tempo and keeps that timing for a day only, so the phone has it with no connection and asks the tempo again after the day.
  A song with no timed lyrics still asks, so a far tempo shows.
  A chart whose tempo is more than a quarter from it is not timed, and Edit chart tells a person who may change the chart both tempos.
- **Finding the recording with no Listen pick (PLS-767 part 4):** `Listen/RecordingFinder.swift`, after this phone's Apple Music pick (a Spotify pick is passed over, PLS-1065), takes the first Spotify or Apple Music link on this Sunday's lineup entry for the song, else searches by title.
  A Spotify track link sends `GET /v1/track?ids=<Spotify track id>` (only that id; the answer gives the title, artists and length); an Apple Music link is read from MusicKit's catalog on the phone, not from ReccoBeats, and only once Apple Music is allowed and ready (`AppleMusicPlayback.access == .ready`, read without showing Apple's permission sheet); until then the link is passed over and nothing is kept for it; the search is the same `GET /v1/track/search?searchText=<title>&size=25` (the artist is not sent: with it in the text the service answered nothing), and keeps the first track whose title is the song's (or begins with it), whose artists include the song's first performer, and whose title does not say live, acoustic or instrumental (a title that is itself such a word keeps it).
  A song with no artist and no link is not looked up.
  What was found, or a miss, is kept per link or per title and performer in `UserDefaults` (`recordingFinder.v1`), never synced and forgotten when the phone is erased; a miss is asked again after a day, a failed call keeps nothing and the next way is tried.
- **Kept on the phone:** per recording (title, first performer, length) in `UserDefaults` (`recordingTempo.v1`), never synced and forgotten when the phone is erased (Start over, or an erasing sign-out or delete): the tempo, or that none was found, with the time asked.
  A miss is asked again after a day.
  A failed call (no connection, an error answer, an unreadable answer) keeps nothing in this store and throws, so the timer can tell it from a miss; the chart is then timed at its own tempo, kept a day.
- **Setup:** none.
  The app sends `User-Agent: PraiseLineup (iOS)`.
- **Limits:** per its Terms of Service (last updated 25 May 2026, read 12 December 2026 at reccobeats.com/terms-of-service) the service needs no key and is free for personal and commercial projects, asks only that nobody abuse or overload it, and may rate-limit or block an address without notice; its track data comes from Spotify, its tempo from its own analysis, and the tempo it lists is one more recording's measure, not read from the church's file.
  It sees the device's network address on each call.
  It covered 14 of 21 well-known worship recordings, so a song may have no tempo.
  **Unverified:** how many of the church's own songs it covers; its rate limits.

## Anonymous usage counts

### TelemetryDeck

- **Dashboard:** [telemetrydeck.com](https://telemetrydeck.com).
  **Unverified:** the exact dashboard address for this app.
- **Used for:** four anonymous signals while a person is signed in: screen opened, practice started (with the tool, the kind of group and a bucket of days to the next date), stage mode used, setlist published.
  The app posts them to `https://nom.telemetrydeck.com/v2/` with no SDK.
- **Set up from scratch:**
  1. Create a TelemetryDeck app and copy its app id.
  2. Put the id into Infisical as `TELEMETRYDECK_APP_ID` in the `dev` environment.
  3. Run `sh ios/Tools/write_telemetrydeck_config.sh`, which writes the git-ignored `ios/Config/TelemetryDeck.local.xcconfig`.
     `release.py upload` runs it before each TestFlight build; the install scripts do not, so a device build from a clean copy of `main` sends nothing, while a build from a working copy that holds the file (written there by hand with the writer) does.
     `upload` writes it only into its own clean clone, which it removes.
- **Without the id:** nothing is sent.
  Tests and launches with a route send nothing, except to a `-plAnalyticsEcho` listener in a Debug build.
- **Privacy:** the label and the manifest list the signal as product interaction, not linked, not used for tracking.
- **Practice days per active install per week** (PLS-751 part 1): the baseline the practice features are judged against.
  A practice day is one day (UTC, as TelemetryDeck counts days) on which an install sent at least one `PraiseLineup.practiceStarted`.
  Run the two queries below in the TelemetryDeck query editor over the same whole weeks.
  For each week, divide the sum of the first query's daily counts by the second query's count.
  **Unverified:** neither query has been run against this app's data yet; check that the editor accepts them before reading a baseline.
  1. Installs practising each day: `{"queryType": "timeseries", "dataSource": "telemetry-signals", "granularity": "day", "relativeIntervals": [{"beginningDate": {"component": "week", "offset": -4, "position": "beginning"}, "endDate": {"component": "week", "offset": -1, "position": "end"}}], "filter": {"type": "selector", "dimension": "type", "value": "PraiseLineup.practiceStarted"}, "aggregations": [{"type": "thetaSketch", "name": "practisingInstalls", "fieldName": "clientUser"}]}`
  2. Active installs each week: the same query with `"granularity": "week"`, no `filter`, and the aggregation named `activeInstalls`.
  To see who practises and how close to a date, run the first query as a `groupBy` on the `group` or `nextDate` payload key.

## Secrets and tooling

### Infisical

- **Dashboard:** the Infisical project with id `4629619f-7f76-42b5-b5e7-b1d139449c3d` (the id appears in the project's scripts, so it is not a secret).
  The instance is Infisical Cloud's EU region, `https://eu.infisical.com`: the owner's `infisical login` signs in there, and the nightly's own login uses it (`INFISICAL_DOMAIN` in `ios/Tools/release_login.py`, which the nightly and the upload share).
- **Used for:** every secret the iOS app needs at build time.
  The reader scripts call the `infisical` command-line tool.
  The `dev` environment holds the three values.
  [SECRETS.md](SECRETS.md) lists them.
  The nightly full run signs in with a machine identity of its own, read-only on the project ([SECRETS.md](SECRETS.md), "The nightly's own Infisical login").
- **Set up from scratch:** create an account, get access to the project, install the `infisical` command-line tool, and run `infisical login`.
  Then add the three `dev` values.
  The owner's Mac is already set up.
  A Mac that runs the nightly also needs the nightly's own login ([SECRETS.md](SECRETS.md)).

### GitHub

- **Repository:** [github.com/rojcarranza/praiselineup](https://github.com/rojcarranza/praiselineup) (the iOS app, `origin`).
  The backend is [github.com/rojcarranza/praiselineup-backend](https://github.com/rojcarranza/praiselineup-backend) (private).
- **Used for:** the code, pull requests (each with an issue it closes, opened by the change's sender), the review and checks Infinitary runs, and the install script's copy of `main`.
  GitHub Actions runs one workflow, `.github/workflows/close-batched-issues.yml`: when Infinitary merges changes through a batch pull request, it closes the issues each change's own pull request named.
  The job installs `gh-axi` from npm, at the version the workflow file pins, and calls it, never plain `gh`.
  It runs no check on pull requests, and each run that closes something takes about one minute of the account's included Actions minutes, since the repository is private.
  Hot reload also comes from GitHub: `ios/Tools/hot_reload.sh` downloads the release of [rojcarranza/stoke](https://github.com/rojcarranza/stoke) that `.stoke.json` pins by version and SHA-256, a public download with no sign-in, once per Mac and release.
- **Set up from scratch:** create the repositories, add your SSH key, and make sure the `gh` command-line tool is signed in and `gh-axi` is installed if you use GitHub from a terminal (`gh-axi` runs `gh` underneath and reads its sign-in).
  Leave GitHub Actions allowed in the repository's settings (the default) so the workflow runs; it asks for its own permission to close issues, so the default read-only workflow permission can stay.

### no-mistakes gate and review

- **Where it lives:** a local tool on the owner's Mac.
  The project's `.no-mistakes.yaml` names the checks it runs: the lint, `baseline lint .` (swift-format against the listed findings, shellcheck, the secret scan, the file-size limit), the guard tests and the unit tests the change reaches (`baseline tests`).
  `baseline` comes from the owner's dotfiles; the gate runs no AI review.
- **Used for:** no task runs it any more: Infinitary's own review and checks replace it.
  The sender pushes the branch to GitHub (`git push origin <branch>`), which `.githooks/pre-push` allows for a branch other than `main` and `release/*` once `baseline gate` has passed on its tree, and opens the pull request with `Closes #<n>` in its text.
  Its files stay in the repository.
- **Set up from scratch:** install no-mistakes and `baseline` from the owner's dotfiles (**unverified** exact steps here), then run `sh scripts/install-gate-guard.sh` once in the repository, and again after `no-mistakes init` or a change to `.githooks`.

### Claude Design

- **Dashboard:** [the PraiseLineup design system](https://claude.ai/artifact/4atLavLEZ54F9rBxemXhqE)
- **Used for:** the design source.
  Its export is `design-system/delivered/` in this repository (see [design-system/README.md](../design-system/README.md)).
  Design and UI changes start there.

### Public pages on the live server

- **Address:** the live server serves a privacy policy at `/privacy` and a support page at `/support`, both under the prod host.
  App Store Connect needs both URLs.
- **Status:** **planned** ([app-store/privacy-label.md](app-store/privacy-label.md) and [RELEASE.md](RELEASE.md)).
  Not live yet as far as this page can tell.

## The server's services (summary; the backend documents them)

The app talks to the custom names `praiselineup.com` (live) and `test.praiselineup.com` (test), issue [#314](https://github.com/rojcarranza/praiselineup/issues/314).
The older Cloud Run `run.app` addresses keep serving app versions from before the switch.

These run the backend, not the app.
Their details, secrets and set-up steps are in the backend repository: [github.com/rojcarranza/praiselineup-backend](https://github.com/rojcarranza/praiselineup-backend), starting from its `docs/TECH-SPEC.md`.
Its README is being written by the backend's own documentation task.

| Service | Dashboard | What it does for the app |
|---|---|---|
| Google Cloud Run | [console.cloud.google.com/run](https://console.cloud.google.com/run) | Hosts the backend in region `europe-west4` (Netherlands): `praiselineup-staging-640068272088` (test) and `praiselineup-prod-640068272088` (live). The number is the Google Cloud project number in their `run.app` hostnames. The custom names `praiselineup.com` and `test.praiselineup.com` map onto the live and test services. |
| Cloud Build | Cloud Build in the same console | Named by `cloudbuild.yaml` in the backend repository. **Unverified:** what that file builds and deploys. |
| Neon Postgres | [console.neon.tech](https://console.neon.tech) | The backend's database. The iOS spec names Frankfurt as its region ([TECH-SPEC.md](TECH-SPEC.md) section 3); **unverified** here. |
| Apple push key (APNs) | Apple Developer, Keys | The backend signs the push requests. Its key is kept in the backend's secret store, not here. |
| Apple and Google token checks | The client ids above | The backend checks the Apple and Google tokens the app sends. |

Route names the app calls are the server's contract.
The backend's `openapi.yaml` is its one contract, and the app's tests decode copies of its real answers (`ios/PraiseLineupTests/Contract`).

## What the app does not use

- **Worship Lineup**, the church's older web app and its database.
  The app never reads or changes them ([TECH-SPEC.md](TECH-SPEC.md) section 15).
- **Analytics SDKs, ad networks, crash SDKs.**
  Crash and hang data come from Apple's MetricKit.
- **A generated API client or a package for the backend.** `APIClient` is written by hand over URLSession.
- **Spotify's audio analysis and recordings' sound.**
  Spotify closed bar and beat analysis to new apps on 27 November 2024 and gives no app a recording's sound, so chord timing reads LRCLIB's timed lyrics and ReccoBeats' tempo instead.
- **Measuring any streaming service's audio.**
  Chord timing never analyses a recording's sound.
  PLS-767's plan read the terms: Apple's Search API previews are streamed only, not downloaded, saved or cached, and may only promote store content; Spotify's developer policy says "Do not analyze the Spotify Content"; Apple's developer agreement 3.3.6(D) says MusicKit content cannot be synchronized with any other content.
  Apple's on-device Music Understanding framework (iOS 27) worked in a lab run on previews but is not used, for those terms.
  **Open (PLS-781):** the chord light that follows Spotify or Apple Music playback may fall under the "synchronize" clauses (Spotify: "Do not synchronize any sound recordings with any visual media"); check it before the `chord-timing` switch is turned on for everyone.
- **Any music provider's catalogue download.**
  Songs come from the person's own files, the church's own sheets or the owner's licensed catalog on the backend, which the owner fills by hand in Owner admin.
